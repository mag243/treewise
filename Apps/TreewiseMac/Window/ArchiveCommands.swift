import AppKit
import TreewiseCore
import TreewiseUI

/// Extracting and compressing the window's selection, shared by the File menu,
/// the context menu and the command bar (ADR 0074).
@MainActor
struct ArchiveCommands {
    let browser: BrowserState
    let undoManager: UndoManager?

    /// Asks where to extract the archive, starting at the folder it is in,
    /// and extracts it to a new folder there.
    func extract() {
        Task {
            guard let archive = await browser.archiveToExtract(), let parent = archive.parentID
            else { return }
            askWhereToExtract(archive, startingAt: parent)
        }
    }

    private func askWhereToExtract(_ archive: FileItem, startingAt parent: FileItem.ID) {
        guard let window = NSApp.keyWindow else { return }
        let name = ShortName.text(archive.name, most: ShortName.mostInTitle)
        FolderChooser(
            title: String(localized: "Extract “\(name)”"), titleHelp: archive.name,
            button: String(localized: "Extract"), saysTo: true, start: parent
        ).present(on: window) { [browser, undoManager] folder in
            Task { await browser.extractSelection(to: folder, undoManager: undoManager) }
        }
    }

    /// Compresses the selection to a new archive beside it.
    func compress(to format: ArchiveFormat) {
        Task { await browser.compressSelection(to: format, undoManager: undoManager) }
    }
}
