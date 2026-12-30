import Foundation

/// Moves or copies items into a folder one by one, settling name conflicts
/// with a resolver (PLAN.md §4.2, ADR 0018).
///
/// A copy into the item's own folder keeps both without asking. Cancelling, Stop or a
/// failure ends the run; what was done stays done and is in the result's undo record. An
/// item being replaced is back in its place when the one that replaces it does not arrive.
struct TransferRunner {
    /// The start of the name an item has while the folder it was in goes to the Trash; the
    /// same as a partial copy's, which no list shows.
    static let interimPrefix = ".treewise-partial-"

    let operations: any FileOperating
    let resolver: any ConflictResolving
    let progress: @Sendable (OperationProgress) -> Void
    /// Pauses and stops the run, inside a file too (ADR 0026).
    let control: TransferControl

    /// An item that landed, with its place among those to transfer and where it came from.
    private struct Landed {
        let index: Int
        let source: FileItem.ID
        let item: FileItem
    }

    /// Where the items go, and what is done so far.
    private struct Run {
        let folder: FileItem.ID
        let mode: TransferMode
        /// The items in `folder`, by the key their names are compared with.
        var present: [String: FileItem]
        let totalBytes: Int64
        var doneBytes: Int64 = 0
        var landed: [Landed] = []
        var undo: [UndoRecord] = []

        /// The undo record runs the steps backwards, so an item goes back into a folder after
        /// that folder came back. One that cannot go back leaves the others to go.
        func result(stopped: Bool = false, failure: FileSystemError? = nil) -> OperationResult {
            let landed = landed.sorted { $0.index < $1.index }
            return OperationResult(
                items: landed.map(\.item), undo: .each(undo.reversed()), stopped: stopped,
                handled: landed.map(\.source), failure: failure)
        }
    }

    /// An item in the folder, and what takes it back.
    private struct Landing {
        let item: FileItem
        let undo: UndoRecord
    }

    /// - Throws: when nothing was done yet; a later failure is in the result. `intoItself` when
    ///   an item is the folder or holds it: a copy would copy itself.
    func run(_ items: [FileItem], to folder: FileItem.ID, mode: TransferMode) async throws
        -> OperationResult
    {
        let above = await ancestors(of: folder).union([folder])
        if let holder = items.first(where: { above.contains($0.id) }) {
            throw FileSystemError.intoItself(holder.id)
        }
        let sizes = try await bytesToCopy(items, to: folder, mode: mode)
        var run = Run(
            folder: folder, mode: mode,
            present: try await keyed(operations.itemsByName(in: folder).values),
            totalBytes: sizes.reduce(0, +))
        // Reported before the first item, so a single long copy shows its progress while it runs.
        progress(OperationProgress(completedBytes: 0, totalBytes: run.totalBytes))
        do {
            for index in await order(of: items, among: run.present) {
                guard !Task.isCancelled, await control.untilResumed(),
                    try await handle(items[index], at: index, in: &run)
                else { return run.result(stopped: true) }
                run.doneBytes += sizes[index]
                progress(
                    OperationProgress(
                        completedBytes: run.doneBytes, totalBytes: run.totalBytes))
            }
        } catch FileSystemError.cancelled {
            return run.result(stopped: true)
        } catch {
            guard !run.undo.isEmpty else { throw error }
            return run.result(failure: FileSystemError(error))
        }
        return run.result()
    }

    /// Lands one item; one that is in the folder already stays there.
    ///
    /// - Returns: false when the resolver stopped the run.
    private func handle(_ item: FileItem, at index: Int, in run: inout Run) async throws -> Bool {
        guard let origin = item.parentID, !(run.mode == .move && origin == run.folder) else {
            return true
        }
        let landing: Landing
        if let clash = run.present[ConflictResolver.comparisonKey(item.name)] {
            let copyingInPlace = run.mode == .copy && origin == run.folder
            switch await decide(clash, item, copyingInPlace: copyingInPlace) {
            case .stop:
                return false
            case .keepBoth:
                let name = ConflictResolver.availableName(
                    for: item.name, kind: item.kind, among: run.present.values.map(\.name))
                landing = try await land(item, as: name, in: run)
            case .replace:
                landing = try await replace(clash, with: item, in: &run)
            }
        } else {
            landing = try await land(item, as: item.name, in: run)
        }
        run.present[ConflictResolver.comparisonKey(landing.item.name)] = landing.item
        run.landed.append(Landed(index: index, source: item.id, item: landing.item))
        run.undo.append(landing.undo)
        return true
    }

    /// Moves `clash` to the Trash and lands `item` under its name. When `item` does not
    /// arrive, `clash` comes back.
    private func replace(_ clash: FileItem, with item: FileItem, in run: inout Run) async throws
        -> Landing
    {
        if clash.isContainer, await ancestors(of: item.id).contains(clash.id) {
            return try await replace(clash, withInner: item, in: &run)
        }
        let trashed = try await operations.trash(clash.id)
        do {
            let landing = try await land(item, as: item.name, in: run)
            return Landing(
                item: landing.item, undo: .sequence([landing.undo, .restore([trashed])]))
        } catch {
            await putBack(trashed, in: &run)
            throw error
        }
    }

    /// Replaces a folder with an item from inside it, which leaves the folder first, under a
    /// hidden name, so that it does not go to the Trash with it.
    private func replace(
        _ clash: FileItem, withInner item: FileItem, in run: inout Run
    ) async throws -> Landing {
        let waiting = try await land(item, as: Self.interimPrefix + UUID().uuidString, in: run)
        do {
            let trashed = try await operations.trash(clash.id)
            do {
                let landed = try await operations.move(
                    waiting.item, into: run.folder, as: item.name)
                guard run.mode == .move else {
                    return Landing(
                        item: landed,
                        undo: .sequence([.trash([landed.id]), .restore([trashed])]))
                }
                let hidden = Relocation(
                    item: landed.id, folder: run.folder, name: waiting.item.name)
                return Landing(
                    item: landed,
                    undo: .together([.relocate([hidden]), .restore([trashed]), waiting.undo]))
            } catch {
                await putBack(trashed, in: &run)
                throw error
            }
        } catch {
            // Nothing stays under the hidden name: a copy is Treewise's own and goes for good.
            if run.mode == .move {
                _ = try? await operations.undo(waiting.undo)
            } else {
                try? await operations.deletePermanently(waiting.item.id)
            }
            throw error
        }
    }

    /// Puts a replaced item back; one that cannot come back now stays in the undo record.
    private func putBack(_ trashed: TrashedItem, in run: inout Run) async {
        guard (try? await operations.restore(trashed)) == nil else { return }
        run.undo.append(.restore([trashed]))
    }

    /// The order the items are handled in: one that may replace the folder another item is
    /// in comes after it, so that the other has left the folder by then.
    private func order(of items: [FileItem], among present: [String: FileItem]) async -> [Int] {
        let clashes = items.indices.filter {
            present[ConflictResolver.comparisonKey(items[$0].name)]?.isContainer == true
        }
        guard !clashes.isEmpty, items.count > 1 else { return Array(items.indices) }
        var above: [Set<FileItem.ID>] = []
        for item in items { above.append(await ancestors(of: item.id)) }
        let last = clashes.filter { index in
            guard let clash = present[ConflictResolver.comparisonKey(items[index].name)] else {
                return false
            }
            return items.indices.contains { $0 != index && above[$0].contains(clash.id) }
        }
        return items.indices.filter { !last.contains($0) } + last
    }

    private func ancestors(of id: FileItem.ID) async -> Set<FileItem.ID> {
        Set((try? await operations.ancestorIDs(of: id)) ?? [])
    }

    /// Moves or copies one item into the folder under `name`, reporting each of its files on
    /// top of the bytes done before it.
    private func land(_ item: FileItem, as name: String, in run: Run) async throws -> Landing {
        let (done, total, progress) = (run.doneBytes, run.totalBytes, progress)
        let onFile: FileCopyProgress = { file, copied in
            progress(
                OperationProgress(
                    completedBytes: done + copied, totalBytes: total, currentName: file))
        }
        let landed =
            run.mode == .move
            ? try await operations.move(
                item, into: run.folder, as: name, onFile: onFile, control: control)
            : try await operations.copy(
                item, into: run.folder, as: name, onFile: onFile, control: control)
        guard run.mode == .move, let origin = item.parentID else {
            return Landing(item: landed, undo: .trash([landed.id]))
        }
        return Landing(
            item: landed,
            undo: .relocate([Relocation(item: landed.id, folder: origin, name: item.name)]))
    }

    /// The bytes each item will copy: all of a copy and of a move to another
    /// volume, none of a move within the volume, which is a rename.
    private func bytesToCopy(_ items: [FileItem], to folder: FileItem.ID, mode: TransferMode)
        async throws -> [Int64]
    {
        let volume = try await operations.item(at: folder).volume
        var sizes: [Int64] = []
        for item in items {
            let copies = mode == .copy || item.volume != volume
            sizes.append(copies ? try await operations.byteCount(of: item) : 0)
        }
        return sizes
    }

    private func decide(_ existing: FileItem, _ incoming: FileItem, copyingInPlace: Bool) async
        -> ConflictDecision
    {
        copyingInPlace ? .keepBoth : await resolver.decide(existing: existing, incoming: incoming)
    }

    private func keyed(_ items: some Sequence<FileItem>) -> [String: FileItem] {
        Dictionary(items.map { (ConflictResolver.comparisonKey($0.name), $0) }) { first, _ in first
        }
    }
}
