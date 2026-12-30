import Foundation

extension FileOperating {
    /// Performs an undo record, and returns the record that redoes it. An item that cannot go
    /// back leaves the others to go; only a `sequence` ends there, as its later steps need the
    /// earlier ones. What was done is in the record that redoes it (ADR 0018).
    ///
    /// - Throws: when nothing could be undone.
    @discardableResult
    public func undo(_ record: UndoRecord) async throws -> OperationResult {
        switch record {
        case .none:
            return OperationResult(items: [], undo: .none)
        case .relocate(let relocations):
            return try await relocate(relocations)
        case .trash(let ids):
            var trashed: [TrashedItem] = []
            let failure = try await goingOn(ids) { trashed.append(try await trashEvenLocked($0)) }
            return OperationResult(
                items: [], undo: .restore(trashed), handled: trashed.map(\.originalID),
                failure: failure)
        case .restore(let trashed):
            var restored: [FileItem] = []
            let failure = try await goingOn(trashed) { restored.append(try await restore($0)) }
            return OperationResult(
                items: restored, undo: .trash(restored.map(\.id)), failure: failure)
        case .archiveVersion(let version):
            guard let archives = self as? any ArchiveOperating else {
                throw FileSystemError.notWritable(version.archive)
            }
            return OperationResult(
                items: [], undo: .archiveVersion(try await archives.restore(version)))
        case .sequence(let records):
            return try await undo(records, goesOn: false) { .sequence($0) }
        case .each(let records):
            return try await undo(records, goesOn: true) { .each($0) }
        case .together(let records):
            let result = try await undo(records, goesOn: false) { .together($0) }
            if let failure = result.failure {
                try await undo(result.undo)
                throw failure
            }
            return result
        }
    }

    /// Undoes `records` in order, past one that fails where it `goesOn`; `redoing` makes the
    /// record of the steps done.
    private func undo(
        _ records: [UndoRecord], goesOn: Bool, redoing: ([UndoRecord]) -> UndoRecord
    ) async throws -> OperationResult {
        var all = OperationResult(items: [], undo: .none)
        var redo: [UndoRecord] = []
        for step in records where goesOn || all.failure == nil {
            do {
                let result = try await undo(step)
                all.items += result.items
                all.moved += result.moved
                all.handled += result.handled
                redo.insert(result.undo, at: 0)
                all.failure = all.failure ?? result.failure
            } catch {
                all.failure = all.failure ?? FileSystemError(error)
            }
        }
        if redo.isEmpty, let failure = all.failure { throw failure }
        all.undo = redoing(redo)
        return all
    }

    /// Runs `body` for each element, past those that fail.
    ///
    /// - Returns: why the first that failed did, or nil when every element was done.
    /// - Throws: that error when none was done.
    private func goingOn<Element>(
        _ elements: [Element], _ body: (Element) async throws -> Void
    ) async throws -> FileSystemError? {
        var failures: [FileSystemError] = []
        for element in elements {
            do { try await body(element) } catch { failures.append(FileSystemError(error)) }
        }
        if let first = failures.first, failures.count == elements.count { throw first }
        return failures.first
    }

    private func relocate(_ relocations: [Relocation]) async throws -> OperationResult {
        var items: [FileItem] = []
        var moved: [MovedItem] = []
        var back: [Relocation] = []
        let failure = try await goingOn(relocations) { relocation in
            let item = try await item(at: relocation.item)
            guard let origin = item.parentID else { throw FileSystemError.notWritable(item.id) }
            let result = try await move(item, into: relocation.folder, as: relocation.name)
            items.append(result)
            moved.append(MovedItem(from: item.id, to: result.id))
            back.append(Relocation(item: result.id, folder: origin, name: item.name))
        }
        var result = OperationResult(items: items, undo: .relocate(back), failure: failure)
        result.moved = moved
        return result
    }
}
