import Foundation
import TreewiseCore

/// Cut, Copy, Paste and Move Item Here (PLAN.md §4.3, ADR 0022).
extension BrowserState {
    /// Puts the selection on the clipboard to be moved (⌘X), unless an item
    /// of it cannot be moved.
    public func cutSelection() {
        guard canCutSelection else { return }
        clipboard = ClipboardModel(items: selectedItems, mode: .cut)
    }

    /// Puts the selection on the clipboard to be copied (⌘C), unless an item
    /// of it cannot be copied.
    public func copySelection() {
        guard canCopySelection else { return }
        clipboard = ClipboardModel(items: selectedItems, mode: .copy)
    }

    /// Pastes the clipboard into the focused pane's folder (⌘V): cut items
    /// move and leave the clipboard empty, copied items stay on it.
    public func paste(resolver: any ConflictResolving, undoManager: UndoManager?) async {
        guard let clipboard, canAddItems else { return }
        guard clipboard.mode == .copy else {
            return await move(clipboard, resolver: resolver, undoManager: undoManager)
        }
        let folder = layout.focusedPane.activeTab.folder
        await transfer(
            clipboard.items, to: folder,
            mode: await pasteMode(of: clipboard.items, into: folder, cut: false),
            resolver: resolver, undoManager: undoManager)
    }

    /// Moves what is on the clipboard into the focused pane's folder and takes it off the
    /// clipboard; what was put there meanwhile stays, and so does what a stop left behind.
    private func move(
        _ clipboard: ClipboardModel, resolver: any ConflictResolving, undoManager: UndoManager?
    ) async {
        guard sharedClipboard.moving != clipboard else { return }
        sharedClipboard.moving = clipboard
        defer { if sharedClipboard.moving == clipboard { sharedClipboard.moving = nil } }
        let folder = layout.focusedPane.activeTab.folder
        let done = await transfer(
            clipboard.items, to: folder,
            mode: await pasteMode(of: clipboard.items, into: folder, cut: true),
            resolver: resolver, undoManager: undoManager)
        if done { self.clipboard = self.clipboard?.removing(Set(clipboard.items.map(\.id))) }
    }

    /// Pastes items from outside Treewise, such as files copied in Finder, into
    /// the focused pane's folder; they are always copied.
    public func pasteItems(
        _ items: [FileItem], resolver: any ConflictResolving, undoManager: UndoManager?
    ) async {
        guard canAddItems else { return }
        let folder = layout.focusedPane.activeTab.folder
        await transfer(items, to: folder, mode: .copy, resolver: resolver, undoManager: undoManager)
    }

    /// Moves the items on the clipboard into the focused pane's folder, also
    /// when they were copied, and empties the clipboard: ⌥⌘V (ADR 0022).
    public func moveHere(resolver: any ConflictResolving, undoManager: UndoManager?) async {
        guard let clipboard, canAddItems else { return }
        await move(clipboard, resolver: resolver, undoManager: undoManager)
    }

    /// How items land in a folder: cut items move, unless that would cross
    /// the edge of an archive (ADR 0078).
    private func pasteMode(of items: [FileItem], into folder: FileItem.ID, cut: Bool) async
        -> TransferMode
    {
        guard let target = try? await fileSystem.item(at: folder) else {
            return cut ? .move : .copy
        }
        return TransferPlanner.pasteMode(of: items, onto: target, cut: cut)
    }
}
