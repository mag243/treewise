import Foundation
import TreewiseCore

/// Sending items to a folder that is not shown: Move to, Copy to and the other window.
extension BrowserState {
    /// Copies or moves the selection into `folder`, such as the folder of the
    /// other window: Copy and Move to Other Window (ADR 0037). The drag rules
    /// decide whether it may go there, as for a drop with ⌥ or ⌘.
    public func send(
        selectionTo folder: FileItem.ID, mode: TransferMode, resolver: any ConflictResolving,
        undoManager: UndoManager?
    ) async {
        await send(
            selectedItems, to: folder, mode: mode, resolver: resolver, undoManager: undoManager)
    }

    /// Copies or moves `items` into `folder`, as Move to and Copy to do with what is checked
    /// (ADR 0204), by the same rules.
    public func send(
        _ items: [FileItem], to folder: FileItem.ID, mode: TransferMode,
        resolver: any ConflictResolving, undoManager: UndoManager?
    ) async {
        guard !items.isEmpty, let target = try? await fileSystem.item(at: folder) else { return }
        await drop(
            items, onto: target, modifiers: mode == .copy ? .option : .command,
            resolver: resolver, undoManager: undoManager)
    }

    /// Says where `items` went by `step`, unless a half of the window shows it.
    func noteTransfer(
        of items: [FileItem], to folder: FileItem.ID, mode: TransferMode, step: UndoMark?
    ) async {
        guard !layout.panes.contains(where: { $0.activeTab.folder == folder }),
            let target = try? await fileSystem.item(at: folder)
        else { return }
        transferStep = step
        transferNote = TransferNote(
            mode: mode, item: items.count == 1 ? items[0].name : nil, count: items.count,
            folder: folder, folderName: target.name)
    }
}
