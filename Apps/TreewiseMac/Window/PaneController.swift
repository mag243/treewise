import AppKit
import TreewiseCore
import TreewiseFileSystem
import TreewiseModuleInterface
import TreewiseUI

/// One half of a window, or its only one: the folder's list or icons, with a message over
/// them when the folder is empty or cannot be read, the status bar with the view buttons,
/// and while the window is split a caption naming the folder (ADR 0154).
@MainActor
final class PaneController: NSViewController {
    private static let messagePadding: CGFloat = 20

    let browser: BrowserState
    private let folderArea = NSView()
    let message = NSTextField(wrappingLabelWithString: "")
    /// Searches the subfolders too, where the folder shown has nothing (ADR 0202).
    private(set) lazy var lookBelow = SettingsForm.button("Search Subfolders") { [weak self] in
        guard let self, let pane = browser.layout.pane(at: paneIndex) else { return }
        browser.setSearchesSubfolders(true, in: pane.activeTabID)
    }
    private(set) lazy var messageRows = NSStackView(views: [message, lookBelow])
    /// What the window's views share, such as whether the user is in the search field.
    let model: WindowModel
    private(set) lazy var searchBar = SearchBar(browser: browser)
    let searchLine = PaneController.separator()
    private lazy var statusBar = PaneStatusBar { [weak self] mode in
        guard let self else { return }
        browser.focusPane(paneIndex)
        browser.setViewMode(mode, of: paneIndex)
    }
    private let caption = PaneCaption()
    private lazy var templateBar = TemplateBarView(browser: browser)
    private lazy var smartFilingBar = SmartFilingBarView(browser: browser)
    private let list = FileTableCoordinator()
    private let grid = FileGridCoordinator()
    private lazy var listView = list.makeScrollView()
    private lazy var gridView = grid.makeScrollView()
    /// The downloads running among the files shown, with their fractions done (ADR 0051).
    private var downloads: [FileItem.ID: Double] = [:]
    /// The files kept only online whose downloads are followed.
    private var followed: [FileItem.ID]?
    private var following: Task<Void, Never>?
    /// The folders in the list that were looked at for a pattern.
    private var foldersLookedAt: Set<FileItem.ID> = []

    /// The pane this half shows: 0, or 1 for the right half of a split (ADR 0154).
    let paneIndex: Int

    init(browser: BrowserState, model: WindowModel, paneIndex: Int) {
        self.browser = browser
        self.model = model
        self.paneIndex = paneIndex
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    /// How firmly the bars above the list and the status bar keep their own height.
    private static let barHugging = NSLayoutConstraint.Priority(999)

    override func loadView() {
        message.alignment = .center
        message.isSelectable = false
        messageRows.orientation = .vertical
        let rows = NSStackView(views: [
            caption, searchBar, searchLine, templateBar, smartFilingBar, folderArea,
            Self.separator(), statusBar,
        ])
        rows.orientation = .vertical
        rows.spacing = 0
        rows.alignment = .leading
        // The height left over goes to the folder, never between the rows, so the status
        // bar sits at the bottom with the same height in either half.
        rows.distribution = .fill
        for row in rows.arrangedSubviews {
            row.widthAnchor.constraint(equalTo: rows.widthAnchor).isActive = true
        }
        folderArea.setContentHuggingPriority(.defaultLow, for: .vertical)
        // Above any other wish for height in the half, so a bar never stretches by chance.
        for bar in [searchBar, templateBar, smartFilingBar, statusBar] as [NSStackView] {
            bar.setHuggingPriority(Self.barHugging, for: .vertical)
        }
        view = rows
        Observing.follow(self) { $0.update() }
    }

    override func viewWillAppear() {
        super.viewWillAppear()
        update()
    }

    override func viewDidDisappear() {
        super.viewDidDisappear()
        following?.cancel()
        following = nil
        followed = nil
    }

    private func update() {
        // Observation can bring a change once more after the pane is gone.
        guard let pane = browser.layout.pane(at: paneIndex) else { return }
        let tab = pane.activeTabID
        let content = browser.content(of: tab)
        let items = browser.visibleItems(of: tab)
        if view.window != nil { followDownloads(of: items.filter(\.isOnlyOnline).map(\.id)) }
        showFolder(content: content, items: items, tab: tab)
        showMessage(content: content, isEmpty: items.isEmpty)
        // A search that finds nothing does not make the folder empty.
        templateBar.follow(folder: content.search.isActive ? nil : content.folder, items: items)
        let isFocused = browser.layout.focusedPaneIndex == paneIndex
        followSearch(of: tab, results: items.count, isFocused: isFocused)
        follow(selected: items.filter { content.selection.contains($0.id) }, isFocused: isFocused)
        caption.isHidden = !browser.layout.isSplit
        caption.show(folder: content.folder?.name ?? "", isActive: isFocused)
        let counts = statusText(items: items, content: content)
        let note = isFocused ? browser.transferNote : nil
        let said = isFocused ? browser.statusMessage ?? note.map(TransferNoteText.text) : nil
        statusBar.show(
            counts: said ?? counts,
            mode: browser.viewMode(of: paneIndex))
        statusBar.show(
            note: note,
            goTo: { [browser, paneIndex] folder in
                Task { await browser.navigate(pane: paneIndex, to: folder) }
            }, undo: { SharedUndo.manager.undo() })
        statusBar.show(branch: browser.gitRepositoryStatus(of: tab))
    }

    /// Gives this half's list or icons the keyboard focus, as when Split View opens it.
    func takeFocus() {
        let folderView = browser.viewMode(of: paneIndex) == .list ? listView : gridView
        view.window?.makeFirstResponder(folderView.documentView)
    }

    // MARK: - The folder

    private func showFolder(content: TreewiseUI.TabContent, items: [FileItem], tab: TabModel.ID) {
        let isActive = browser.layout.focusedPaneIndex == paneIndex
        let renameRequest = isActive ? browser.renameRequest : nil
        let revealRequest = isActive ? browser.revealRequest : nil
        let actions = actions(for: tab)
        let gitStates = Dictionary(
            uniqueKeysWithValues: items.compactMap { item in
                browser.gitState(of: item, in: tab).map { (item.id, $0) }
            })
        let folderPatterns = folderPatterns(of: items)
        let smartFiling = content.folder.map(smartFiling(in:)) ?? [:]
        // Results are of many folders, so a drop beside them has no one place to go.
        let folder = content.showsResults ? nil : content.folder
        switch browser.viewMode(of: paneIndex) {
        case .list:
            show(listView)
            list.update(
                with: FileTableContent(
                    folder: folder, items: items, selection: content.selection,
                    searchedFolder: content.showsResults ? content.folder?.id : nil,
                    sort: browser.shownSort(of: tab, pane: paneIndex),
                    columns: browser.settings.tableColumns,
                    isActive: isActive, cutItems: cutItems,
                    renameRequest: renameRequest, revealRequest: revealRequest,
                    downloads: downloads, gitStates: gitStates,
                    folderPatterns: folderPatterns, smartFiling: smartFiling,
                    showsExtensions: browser.settings.showsExtensions,
                    rowHeight: browser.settings.rowDensity.rowHeight,
                    columnsGiveWay: browser.layout.isSplit, actions: actions))
        case .icons:
            show(gridView)
            grid.update(
                with: FileGridContent(
                    folder: folder, items: items, selection: content.selection,
                    isActive: isActive, cutItems: cutItems, renameRequest: renameRequest,
                    revealRequest: revealRequest, downloads: downloads, gitStates: gitStates,
                    folderPatterns: folderPatterns, smartFiling: smartFiling,
                    showsExtensions: browser.settings.showsExtensions,
                    actions: actions))
        }
    }

    /// The patterns kept for the folders shown, to mark them with (ADR 0195). A folder is
    /// looked at when it comes into the list, so one made again under the same name is too.
    private func folderPatterns(of items: [FileItem]) -> [FileItem.ID: String] {
        guard browser.settings.marksNamePatterns else { return [:] }
        let folders = Set(items.filter(\.isContainer).map(\.id))
        AppServices.folderPatterns.look(at: folders.subtracting(foldersLookedAt))
        foldersLookedAt = folders
        return AppServices.folderPatterns.patterns.filter { folders.contains($0.key) }
    }

    /// Puts `folderView` in the folder's place, under the message.
    private func show(_ folderView: NSView) {
        guard folderView.superview !== folderArea else { return }
        for subview in folderArea.subviews { subview.removeFromSuperview() }
        for subview in [folderView, messageRows] {
            subview.translatesAutoresizingMaskIntoConstraints = false
            folderArea.addSubview(subview)
        }
        let padding = Self.messagePadding
        NSLayoutConstraint.activate([
            folderView.leadingAnchor.constraint(equalTo: folderArea.leadingAnchor),
            folderView.trailingAnchor.constraint(equalTo: folderArea.trailingAnchor),
            folderView.topAnchor.constraint(equalTo: folderArea.topAnchor),
            folderView.bottomAnchor.constraint(equalTo: folderArea.bottomAnchor),
            messageRows.centerXAnchor.constraint(equalTo: folderArea.centerXAnchor),
            messageRows.centerYAnchor.constraint(equalTo: folderArea.centerYAnchor),
            messageRows.leadingAnchor.constraint(
                greaterThanOrEqualTo: folderArea.leadingAnchor, constant: padding),
            messageRows.trailingAnchor.constraint(
                lessThanOrEqualTo: folderArea.trailingAnchor, constant: -padding),
        ])
    }

    /// Says why the folder shows nothing: it cannot be read, or nothing in it
    /// is shown.
    private func showMessage(content: TreewiseUI.TabContent, isEmpty: Bool) {
        if let failure = content.failure {
            message.stringValue = FailureMessage.text(for: failure, locale: .autoupdatingCurrent)
            message.textColor = .labelColor
            messageRows.isHidden = false
            lookBelow.isHidden = true
        } else if isEmpty && content.folder != nil && !content.isSearching {
            showNothingFound(content: content)
        } else {
            messageRows.isHidden = true
        }
    }

    /// The items cut to the clipboard, which the folder dims.
    private var cutItems: Set<FileItem.ID> {
        guard let clipboard = browser.clipboard, clipboard.mode == .cut else { return [] }
        return Set(clipboard.items.map(\.id))
    }

    private func statusText(items: [FileItem], content: TreewiseUI.TabContent) -> String {
        let selected = items.filter { content.selection.contains($0.id) }
        let line = StatusLine.text(
            itemCount: items.count, selectedCount: content.selection.count,
            selectedSize: selected.compactMap(\.size).reduce(0, +),
            availableCapacity: content.availableCapacity, locale: .autoupdatingCurrent)
        if let place = place(ofSelected: selected, content: content) { return line + " · " + place }
        let ready =
            content.folder.map { SmartFilingService.shared.keeper.readyCount(in: $0.id) } ?? 0
        return ready > 0 ? line + " · " + SmartFilingText.ready(ready) : line
    }

    // MARK: - Smart Filing

    /// How sure Treewise is of the folder of each file here with a proposal (ADR 0188).
    private func smartFiling(in folder: FileItem) -> [FileItem.ID: SmartFilingSureness] {
        SmartFilingService.shared.keeper.proposals
            .filter { $0.value.item.parentID == folder.id }.mapValues(\.sureness)
    }

    /// Has the filing bar speak of the files selected, and find out where they belong when
    /// the user asked (ADR 0185).
    private func follow(selected: [FileItem], isFocused: Bool) {
        smartFilingBar.follow(selected)
        guard isFocused, browser.asksWhereToFile else { return }
        browser.asksWhereToFile = false
        smartFilingBar.model.ask(about: selected)
    }

    // MARK: - Downloads

    /// Follows the downloads of `files`, when they are others than those followed.
    /// A download that ends changes the file, so the folder is read again,
    /// which also ends this following for that file.
    private func followDownloads(of files: [FileItem.ID]) {
        guard files != followed else { return }
        followed = files
        following?.cancel()
        following = Task { [weak self] in
            for await report in DownloadMonitor().downloads(of: files) {
                guard let self else { return }
                let ended = report.count < downloads.count
                show(downloads: report)
                if ended { await browser.readAgain(pane: paneIndex) }
            }
            self?.show(downloads: [:])
        }
    }

    private func show(downloads report: [FileItem.ID: Double]) {
        guard downloads != report else { return }
        downloads = report
        update()
    }

    static func separator() -> NSView {
        let box = NSBox()
        box.boxType = .separator
        return box
    }
}
