import AppKit
import TreewiseCore
import TreewiseFileSystem
import TreewiseUI

/// Asks for a folder in a window of Treewise's own, a sheet with Go to Folder's field in it
/// (ADR 0204), in place of macOS's Open panel.
@MainActor
struct FolderChooser {
    /// The size the sheet opens with the first time: with two lists, and with places beside
    /// one.
    private static let sendingSize = CGSize(width: 780, height: 560)
    private static let choosingSize = CGSize(width: 560, height: 480)

    /// What the sheet is for, as its title.
    let title: String
    /// The name of what it acts on, whole, where the title shortens it.
    var titleHelp: String?
    /// What its button does.
    let button: String
    /// Whether something goes to the folder, so the line at the foot says to where.
    var saysTo = false
    /// The folder it opens with.
    let start: FileItem.ID

    /// Asks for a folder on `window` and gives the one chosen to `choose`, once the sheet has
    /// gone, so what follows can show as a sheet itself.
    func present(on window: NSWindow, then choose: @escaping @MainActor (FileItem.ID) -> Void) {
        present(sending: nil, on: window) { folder, _ in choose(folder) }
    }

    /// Asks what of the folder `browser` shows goes along and where to, for Move to and
    /// Copy to, with its selection checked.
    static func send(
        _ mode: TransferMode, from browser: BrowserState, on window: NSWindow,
        then send: @escaping @MainActor ([FileItem], FileItem.ID) -> Void
    ) {
        let tab = browser.layout.focusedPane.activeTab
        let shown = browser.visibleItems(of: tab.id)
        let selected = browser.selectedItems
        // The results of a search are in many folders, so only those selected go along.
        let listed = browser.content(of: tab.id).search.isActive ? selected : shown
        let sending = FolderChooserModel.Sending(
            mode: mode, from: tab.folder,
            items: listed.filter { mode == .move ? $0.isMovable : $0.isCopyable },
            checked: Set(selected.map(\.id)))
        FolderChooser(
            title: "",
            button: mode == .move ? String(localized: "Move") : String(localized: "Copy"),
            start: tab.folder
        ).present(sending: sending, on: window, then: { send($1, $0) })
    }

    private func present(
        sending: FolderChooserModel.Sending?, on window: NSWindow,
        then choose: @escaping @MainActor (FileItem.ID, [FileItem]) -> Void
    ) {
        Task { [weak window] in
            let reader = LocalFileSystem(locations: LaunchOptions.locations)
            let locations = (try? await reader.locations()) ?? []
            guard let window, window.attachedSheet == nil else { return }
            let model = FolderChooserModel(
                startingAt: start, sending: sending,
                field: .forApp(locations: locations, shown: start), fileSystem: reader,
                showsHiddenFiles: AppServices.settings.showsHiddenFiles)
            show(model, on: window, then: choose)
            await model.start()
        }
    }

    private func show(
        _ model: FolderChooserModel, on window: NSWindow,
        then choose: @escaping @MainActor (FileItem.ID, [FileItem]) -> Void
    ) {
        let isSending = model.sending != nil
        let controller = FolderChooserController(model: model, words: self)
        let sheet = GrowingSheetWindow(
            controller, keptAs: isSending ? "sendingChooserSize" : "folderChooserSize",
            on: window, first: isSending ? Self.sendingSize : Self.choosingSize,
            least: isSending
                ? FolderChooserController.leastSending : FolderChooserController.leastChoosing)
        controller.finish = { [weak window, weak sheet] folder in
            guard let window, let sheet else { return }
            let items = model.checkedItems
            window.endSheet(sheet)
            guard let folder else { return }
            DispatchQueue.main.async { MainActor.assumeIsolated { choose(folder, items) } }
        }
        window.beginSheet(sheet)
    }
}
