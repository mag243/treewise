import Foundation
import TreewiseCore
import TreewiseUI

/// What the folder view's menus and toolbar do with items: the shared
/// operations of `BrowserState` (ADR 0047), with the scene's undo and the
/// conflict question.
/// What the name overview is opened for.
enum NamesAskedFor {
    /// The selection, or the folder's files when nothing is selected.
    case selection
    /// The folder's files, whatever is selected.
    case wholeFolder
    /// The folder's files, with the pattern recognized in the selected files (ADR 0175).
    case byExample
}

@MainActor
struct ItemActions {
    let browser: BrowserState
    let conflicts: ConflictQuestions
    let undoManager: UndoManager
    /// Opens a folder, or shows a file in Quick Look.
    let open: (FileItem) -> Void
    /// Opens the name overview of the selection, of the folder's files (ADR 0129), or of
    /// the folder's files by example of the selection (ADR 0175).
    let suggestNames: (NamesAskedFor) -> Void
    /// Asks for a name in the folder view's sheet (ADR 0130).
    let askName: (NameSheetRequest) -> Void
    /// Asks for the folder to move or copy items to, where the width is compact and no
    /// second folder shows (ADR 0132); `nil` elsewhere.
    var moveTo: ((MoveToRequest) -> Void)?
    /// Offers items to the system's share sheet, in the same layout (ADR 0132); `nil`
    /// elsewhere.
    var share: (([FileItem]) -> Void)?
    /// Opens Go to Folder (ADR 0213).
    let goToFolder: () -> Void
    /// Shows Info of items (ADR 0210).
    let info: ([FileItem]) -> Void
    /// Opens a folder in a window of its own, where the device shows several (ADR 0134);
    /// `nil` elsewhere.
    var openInNewWindow: ((FileItem) -> Void)?
    /// Shows a search's result in its own folder (ADR 0202); `nil` where no results show.
    var showInEnclosingFolder: ((FileItem) -> Void)?
    /// Opens Save as Template… or New Folders from Template's sheet (ADR 0091); `nil` where
    /// the folder view has no sheet for them.
    var folderStructure: ((FolderStructureRequest) -> Void)?

    /// The saved templates, for New Folders from Template ▸.
    var templates: [FolderTemplate] {
        NameServices.templateList.templates
    }

    /// The structure Copy Structure copied, for Paste Structure… (ADR 0099).
    var copiedStructure: FolderTree? {
        NameServices.templateState.copiedStructure
    }

    /// The template `folder` follows, as its mark shows (ADR 0199, ADR 0210).
    func followed(by folder: FileItem.ID) -> FolderTemplate? {
        guard let name = NameServices.folderPatterns.followed[folder] else { return nil }
        return NameServices.templateList.template(named: name)
    }

    /// The templates whose every folder `folder` holds; none when it cannot be read.
    func templates(fitting folder: FileItem) async -> [FolderTemplate] {
        guard let tree = try? await browser.fileSystem.folderTree(of: folder) else { return [] }
        return templates.filter { $0.fits(tree) }
    }

    /// Stop Following: `folder` keeps the patterns it had; Undo lets it follow again.
    func stop(_ folder: FileItem.ID, following template: FolderTemplate) {
        Task {
            await FollowTemplateModel.stop(
                folder, following: template, links: NameServices.links(for: browser),
                undoManager: undoManager)
            NameServices.templateFoldersChanged.tell()
        }
    }

    /// The folder shown, unless it is no folder on disk, as a place inside an archive.
    var shownFolder: FileItem.ID? {
        let folder = browser.layout.focusedPane.activeTab.folder
        return folder.isInsideArchive ? nil : folder
    }

    /// Whether names can be proposed for what the folder shows.
    var canSuggestNames: Bool {
        browser.canSuggestNames
    }

    /// Whether Paste has something to put in the folder shown.
    var canPaste: Bool {
        browser.clipboard != nil && browser.canAddItems
    }

    /// Whether the folder shown takes new items, such as a new folder.
    var canAddItems: Bool {
        browser.canAddItems
    }

    func cut(_ items: [FileItem]) {
        select(items)
        browser.cutSelection()
    }

    func copy(_ items: [FileItem]) {
        select(items)
        browser.copySelection()
    }

    func paste() {
        Task { await browser.paste(resolver: conflicts.resolver(), undoManager: undoManager) }
    }

    func moveToTrash(_ items: [FileItem]) {
        select(items)
        Task { await browser.moveSelectionToTrash(undoManager: undoManager) }
    }

    /// Opens the name overview of `items`, which become the selection.
    func suggestNames(for items: [FileItem]) {
        select(items)
        suggestNames(.selection)
    }

    /// Opens the name overview of the folder's files with the pattern of `items`, which
    /// become the selection (ADR 0175).
    func suggestNames(byExampleOf items: [FileItem]) {
        select(items)
        suggestNames(.byExample)
    }

    /// Asks for a new name; with `suggests`, with the add-ons' proposals asked at once.
    func rename(_ item: FileItem, suggests: Bool = false) {
        askName(NameSheetRequest(purpose: .rename(item), name: item.name, suggests: suggests))
    }

    /// Whether the add-ons can propose a name for `item` while it is renamed.
    func canSuggestName(for item: FileItem) -> Bool {
        browser.canSuggestName(for: item)
    }

    /// Asks for the new folder's name, "untitled folder" filled in; Create makes it and
    /// Cancel makes nothing (ADR 0130).
    func newFolder() {
        Task {
            guard let name = await browser.proposedNewFolderName() else { return }
            askName(NameSheetRequest(purpose: .newFolder, name: name))
        }
    }

    func isFavorite(_ folder: FileItem) -> Bool {
        browser.isFavorite(folder.id)
    }

    func addFavorite(_ folder: FileItem) {
        Task { await browser.addFavorite(folder.id) }
    }

    func removeFavorite(_ folder: FileItem) {
        Task { await browser.removeFavorite(folder.id) }
    }

    /// The menu acts on the items it was opened for, which become the selection.
    private func select(_ items: [FileItem]) {
        browser.setSelection(Set(items.map(\.id)), in: browser.layout.focusedPane.activeTabID)
    }
}
