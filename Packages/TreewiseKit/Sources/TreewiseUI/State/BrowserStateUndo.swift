import Foundation
import TreewiseCore

extension BrowserState {
    /// Registers the undo of an operation whose record `record` delivers.
    ///
    /// `UndoManager` calls its handlers synchronously and expects the redo to
    /// be registered during the undo, while the undo itself is async. So each
    /// handler starts the inverse in a task and at once registers the next
    /// step, which waits for that task's record (ADR 0018). The inverses run one after
    /// another (`UndoQueue`).
    ///
    /// `alongside` is what the same step changes beside the files, undone after them and
    /// redone after them (ADR 0139). `touching` are the folders whose entries the step
    /// changed, which its undo and redo change again and tell as changed (ADR 0112).
    /// Returns the step's mark, for a button that takes back this step alone (ADR 0215).
    @discardableResult
    func registerUndo(
        _ record: Task<UndoRecord, Never>, name: String, undoManager: UndoManager?,
        alongside: UndoAlongside? = nil, touching: Set<FileItem.ID> = []
    ) -> UndoMark? {
        guard let undoManager else { return nil }
        // The step itself holds the browser, as an undo manager keeps no target alive and the
        // history outlives the window it was made in.
        undoManager.registerUndo(withTarget: self) { [browser = self] _ in
            browser.transferNote = nil
            let inverse = UndoQueue.of(undoManager).run {
                let redo = await browser.performUndo(record.value, touching: touching)
                await alongside?.undo()
                return redo
            }
            browser.registerUndo(
                inverse, name: name, undoManager: undoManager, alongside: alongside?.reversed,
                touching: touching)
        }
        undoManager.setActionName(name)
        let mark = UndoQueue.note(stepOf: undoManager)
        lastStep = mark
        return mark
    }

    /// Performs an undo record and returns the record that redoes it. What changed is told
    /// before the folders shown are read again, as a search under way starts again with that.
    private func performUndo(
        _ record: UndoRecord, touching: Set<FileItem.ID>
    ) async -> UndoRecord {
        guard let operations else { return .none }
        do {
            let result = try await operations.undo(record)
            failure = result.failure
            if case .relocate(let relocations) = record,
                relocations.count == result.items.count
            {
                await relocateFavorites(
                    Array(zip(relocations.map(\.item), result.items.map(\.id))))
            }
            removeResults(record.takenAway.subtracting(result.items.map(\.id)))
            await noteChanged(touching, gone: record.takenAway, arrived: result.items)
            await reloadShownFolders()
            return result.undo
        } catch {
            failure = FileSystemError(error)
            await noteChanged(touching)
            await reloadShownFolders()
            return .none
        }
    }
}

/// What one undoable step changes beside the files, as a template corrected along with the
/// folders renamed (ADR 0139): how to undo it, and how to redo it.
struct UndoAlongside: Sendable {
    let undo: @MainActor @Sendable () async -> Void
    let redo: @MainActor @Sendable () async -> Void

    /// The same change the other way, for the step that redoes it.
    var reversed: UndoAlongside { UndoAlongside(undo: redo, redo: undo) }
}
