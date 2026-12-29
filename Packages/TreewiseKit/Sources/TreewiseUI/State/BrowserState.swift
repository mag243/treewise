import Foundation
import Observation
import TreewiseCore

/// The state of one browser window: its panes and tabs, what each tab shows,
/// the sort order and the sidebar. Every action that names a pane also gives
/// that pane the focus, as clicking into it does.
@MainActor
@Observable
public final class BrowserState {
    /// The window's panes and tabs.
    public internal(set) var layout: PaneLayout
    /// Each pane's sort order and view, in the order of `layout.panes` (ADR 0154).
    ///
    /// Invariant: one for each pane; every change to the number of panes keeps it so.
    var paneLooks = [PaneLook()]
    /// Where a split window's divider is, as the left half's share of the width
    /// (ADR 0154); kept when the window is not split, for the next split.
    public var dividerPosition = BrowserState.equalHalves
    /// The folder a new tab opens at.
    public let homeFolder: FileItem.ID
    /// The sidebar's Favorites.
    public internal(set) var favorites: [FileItem] = []
    /// The chosen favorites whose folders cannot be reached now, in the list's order; the
    /// iPad shows them greyed (ADR 0131).
    public internal(set) var unreachableFavorites: [FileItem.ID] = []
    /// The sidebar's Locations.
    public internal(set) var locations: [FileItem] = []
    /// What each tab shows.
    var contents: [TabModel.ID: TabContent] = [:]
    /// The items cut or copied, waiting to be pasted, on the clipboard this
    /// window shares with the others.
    public internal(set) var clipboard: ClipboardModel? {
        get { sharedClipboard.contents }
        set { sharedClipboard.contents = newValue }
    }
    /// Why the last operation failed, for the window to show; `nil` after a success.
    public internal(set) var failure: FileSystemError?
    /// The items the last Move to Trash could not move as their location has no Trash,
    /// which the user may delete for good instead (ADR 0128); empty otherwise.
    public internal(set) var itemsWithoutTrash: [FileItem] = []
    /// How far the running transfer is, or `nil` when none runs.
    public internal(set) var progress: OperationProgress?
    /// Whether the running transfer is paused.
    public internal(set) var isPaused = false
    /// Whether the focused pane shows its folder as a list or as icons (ADR 0025); each
    /// pane of a split keeps its own (ADR 0154).
    public var viewMode: ViewMode {
        get { viewMode(of: layout.focusedPaneIndex) }
        set { updateLook(of: layout.focusedPaneIndex) { $0.viewMode = newValue } }
    }
    /// An item Treewise just made or renamed, which the list should bring into
    /// view; the list sets it back to `nil` when it does.
    public var revealRequest: FileItem.ID?
    /// A short message the focused pane's status bar shows in place of its counts, as
    /// `Made 14 folders.` after New Folders from Template (ADR 0095); nil shows the counts.
    public var statusMessage: String?
    /// What was last moved or copied to a folder that is not shown (ADR 0204).
    public internal(set) var transferNote: TransferNote?
    /// The step `transferNote` tells of (ADR 0215).
    public internal(set) var transferStep: UndoMark?
    /// The step this window registered last.
    @ObservationIgnored var lastStep: UndoMark?
    /// An item the list should start renaming, such as a new folder; the
    /// list sets it back to `nil` when it starts.
    public var renameRequest: FileItem.ID?
    /// Whether the rename `renameRequest` asks for opens the proposals at once, as Rename
    /// with Suggestions does (ADR 0066); the list sets it back when it starts.
    public var renameSuggests = false
    /// Whether the bar above the focused pane's list is asked where the selection belongs
    /// (ADR 0185); the pane sets it back when its bar starts.
    public var asksWhereToFile = false

    /// The settings the window follows, such as showing hidden items.
    public let settings: BrowserSettings
    /// The licences of paid add-ons, which the app sets; without it, reviews ask with none
    /// (ADR 0071).
    @ObservationIgnored public var licences: LicenceKeeper?
    /// The user's folder structure templates, which the app sets; without it, no review
    /// offers a template's pattern (ADR 0198).
    @ObservationIgnored public var folderTemplates: (any FolderTemplateStoring)?
    /// The lists of the locations that are slow to read, which the iPad's app sets; without
    /// them, a search walks through the folders itself (ADR 0218).
    @ObservationIgnored public var catalogs: FolderCatalogs?
    /// What add-ons found in contents before, which the app sets; without it, a review
    /// reads every file's contents again (ADR 0059).
    @ObservationIgnored public var contentValues: (any ContentValuesKeeping)?
    @ObservationIgnored private let sharedClipboard: SharedClipboard
    /// The folders whose entries this window's operations changed, which the windows that
    /// share it hear (ADR 0112).
    @ObservationIgnored public let folderChanges: FolderChanges
    /// The git state of the folders the windows show, shared by every window; `nil` where
    /// none is read, as on the iPad (ADR 0149).
    @ObservationIgnored public let gitStatus: GitStatusModel?
    /// Where the browser reads its folders from.
    @ObservationIgnored public let fileSystem: any FileSystemProviding
    /// The provider's operations, when it can change files.
    @ObservationIgnored let operations: (any FileOperating)?
    /// The provider's archive engine, when it has one (ADR 0074).
    @ObservationIgnored let archives: (any ArchiveOperating)?
    @ObservationIgnored let watcher: any FolderWatching
    @ObservationIgnored private let kinds: KindFormatter
    @ObservationIgnored var watches: [TabModel.ID: Watch] = [:]
    /// The number of each tab's latest reading; only that reading may show.
    @ObservationIgnored var latestLoads: [TabModel.ID: Int] = [:]
    /// The searches through the folders below that are under way (ADR 0202).
    @ObservationIgnored var searches: [TabModel.ID: Task<Void, Never>] = [:]
    /// The searches each tab left by going to another folder, for Back and Forward.
    @ObservationIgnored var leftSearches: [TabModel.ID: [FileItem.ID: TabContent]] = [:]
    /// The items to select in a tab once the folder it opened is read (ADR 0177).
    @ObservationIgnored var awaitedSelections: [TabModel.ID: AwaitedSelection] = [:]
    /// How long a tab reads a folder it opened before it says it is reading, so a folder
    /// read quickly does not flash the notice (ADR 0121).
    @ObservationIgnored public var readingNoticeDelay = Duration.milliseconds(500)
    /// The archives a tab shows, whose listing and copies are kept (ADR 0076).
    @ObservationIgnored var shownArchives: Set<FileItem.ID> = []
    /// The watch on This Mac, which keeps the Locations current (ADR 0044).
    @ObservationIgnored var locationsWatch: Task<Void, Never>?
    /// Whether `stop()` ended the watches; a reading after it, as at the end of a transfer
    /// that outlives the window, starts none again.
    @ObservationIgnored var isStopped = false
    /// Whether `pauseWatching()` stopped the watches while the app is in the background.
    @ObservationIgnored var isWatchingPaused = false
    /// The transfer that runs, which `cancelOperation()` stops.
    @ObservationIgnored var runningTransfer: Task<OperationResult?, Never>?
    /// The last transfer that waits its turn, or runs; the next one waits for it.
    @ObservationIgnored var queuedTransfer: Task<OperationResult?, Never>?
    /// Pauses, resumes and stops the running transfer (ADR 0026).
    @ObservationIgnored var runningControl: TransferControl?

    /// Creates a window with one tab showing `startFolder`; `start()` loads it.
    /// New tabs open at `homeFolder`, which is the start folder unless given.
    /// Windows that share `clipboard` paste each other's cut and copied items, and those that
    /// share `folderChanges` hear the folders each other's operations changed; `gitStatus`
    /// shows the git state of the folders the panes show.
    public init(
        fileSystem: any FileSystemProviding, watcher: any FolderWatching,
        startFolder: FileItem.ID, homeFolder: FileItem.ID? = nil,
        settings: BrowserSettings = BrowserSettings(store: MemorySettingsStore()),
        clipboard: SharedClipboard = SharedClipboard(),
        folderChanges: FolderChanges = FolderChanges(), gitStatus: GitStatusModel? = nil,
        locale: Locale = .current
    ) {
        sharedClipboard = clipboard
        self.folderChanges = folderChanges
        self.gitStatus = gitStatus
        self.homeFolder = homeFolder ?? startFolder
        self.settings = settings
        self.fileSystem = fileSystem
        operations = fileSystem as? any FileOperating
        archives = fileSystem as? any ArchiveOperating
        self.watcher = watcher
        kinds = KindFormatter(locale: locale)
        layout = PaneLayout(at: startFolder)
    }

    /// Replaces the window's panes, tabs, sort order and view with restored
    /// ones (ADR 0024), before `start()` loads them; every pane gets the one sort order and
    /// view.
    public func restore(_ layout: PaneLayout, sort: ItemSort, viewMode: ViewMode) {
        self.layout = layout
        paneLooks = Array(
            repeating: PaneLook(sort: sort, viewMode: viewMode), count: layout.panes.count)
    }

    /// Replaces the window's panes, tabs and each pane's sort order and view with a
    /// restored window's (ADR 0024, ADR 0154), before `start()` loads them.
    public func restore(_ window: RestoredWindow) {
        layout = window.layout
        dividerPosition = window.dividerPosition ?? Self.equalHalves
        paneLooks =
            window.paneLooks.count == layout.panes.count
            ? window.paneLooks
            : Array(
                repeating: PaneLook(sort: window.sort, viewMode: window.viewMode),
                count: layout.panes.count)
    }

    /// The window's panes, tabs and each pane's sort order and view, for the next launch
    /// (ADR 0024).
    public var snapshot: WindowSnapshot {
        var snapshot = WindowSnapshot(layout: layout, looks: paneLooks)
        // A window that is not split describes no divider, as before there was one.
        snapshot.dividerPosition = layout.isSplit ? dividerPosition : nil
        return snapshot
    }

    /// Loads the sidebar and the folders the panes show.
    public func start() async {
        await reloadFavorites()
        locations = (try? await fileSystem.locations()) ?? []
        watchLocations()
        for pane in layout.panes {
            await load(pane.activeTabID)
        }
    }

    /// What a tab shows.
    public func content(of tab: TabModel.ID) -> TabContent {
        contents[tab] ?? TabContent()
    }

    /// Whether a tab is still reading the folder it opened, whose items it does not
    /// have yet (ADR 0121); reading the folder it shows again does not count.
    public func isReading(_ tab: TabModel.ID) -> Bool {
        guard let folder = layout.tab(tab)?.folder else { return false }
        return content(of: tab).readFolder != folder
    }

    /// Whether a tab has been reading the folder it opened for longer than
    /// `readingNoticeDelay`, so it says it is reading (ADR 0121).
    public func isReadingSlowly(_ tab: TabModel.ID) -> Bool {
        isReading(tab) && content(of: tab).isReadingNoticed
    }

    /// A tab's items as the list shows them: filtered by its search text and sorted.
    public func visibleItems(of tab: TabModel.ID) -> [FileItem] {
        let content = content(of: tab)
        let listed = content.listed
        let shown = settings.showsHiddenFiles ? listed : listed.filter { !$0.isHidden }
        let matching: [FileItem]
        if content.search.isActive && !content.showsResults {
            let matcher = SearchMatcher(content.search, now: .now, calendar: .current)
            matching = shown.filter(matcher.matches)
        } else {
            matching = shown
        }
        let pane = layout.panes.firstIndex { $0.tab(tab) != nil } ?? layout.focusedPaneIndex
        return shownSort(of: tab, pane: pane).sorted(matching, kinds: kinds) {
            gitState(of: $0, in: tab)
        }
    }

    /// The containers inside a folder, by name, for the sidebar tree, with
    /// each archive as the item of its top level (ADR 0076); empty when the
    /// folder cannot be read.
    public func subfolders(of folder: FileItem.ID) async -> [FileItem] {
        let items = (try? await fileSystem.contents(of: folder)) ?? []
        let folders = items.filter { settings.showsHiddenFiles || !$0.isHidden }
            .compactMap { item -> FileItem? in
                if item.isContainer { return item }
                return placeToOpen(for: item).flatMap(ArchivePath.init)
                    .map(ArchiveTree.topLevelItem)
            }
        return ItemSort().sorted(folders, kinds: kinds)
    }

    /// Whether a folder has subfolders, as `subfolders(of:)` counts them; unknown where the
    /// folder does not read quickly, and the sidebar keeps its disclosure triangle until it
    /// is opened (ADR 0108).
    public func subfolderPresence(in folder: FileItem.ID) async -> SubfolderPresence {
        guard fileSystem.readsQuickly(folder) else { return .unknown }
        return (await subfolders(of: folder)).isEmpty ? .absent : .present
    }

    /// The item `renameRequest` names, among everything the focused tab holds, also what
    /// its search hides, so a new folder that does not match the search is still renamed.
    public var renameTarget: FileItem? {
        guard let request = renameRequest else { return nil }
        let content = content(of: layout.focusedPane.activeTabID)
        return (content.items + content.results).first { $0.id == request }
    }

    /// The changes to a folder's entries, as the list follows them, for the sidebar tree to
    /// follow the folders it shows open (ADR 0112). Ending the iteration stops the watching.
    public func changes(of folder: FileItem.ID) -> AsyncStream<Void> {
        watcher.changes(of: folder)
    }

    /// Sorts the focused pane by a column; the same column again flips the direction.
    public func sort(by column: SortColumn) {
        updateLook(of: layout.focusedPaneIndex) { $0.sort = $0.sort.selecting(column) }
    }

    /// Sorts the focused pane by a column in a direction, as the command bar's Sort menu
    /// chooses.
    public func sort(by column: SortColumn, ascending: Bool) {
        updateLook(of: layout.focusedPaneIndex) {
            $0.sort = ItemSort(column: column, ascending: ascending)
        }
    }

    /// Selects an item in a tab: alone, or toggled into the selection when extending.
    public func select(_ id: FileItem.ID, in tab: TabModel.ID, extending: Bool) {
        var content = content(of: tab)
        if !extending {
            content.selection = [id]
        } else if content.selection.contains(id) {
            content.selection.remove(id)
        } else {
            content.selection.insert(id)
        }
        contents[tab] = content
    }

    /// Replaces a tab's selection, keeping only items the tab shows.
    public func setSelection(_ ids: Set<FileItem.ID>, in tab: TabModel.ID) {
        let shown = Set(content(of: tab).listed.map(\.id))
        contents[tab, default: TabContent()].selection = ids.intersection(shown)
    }

    /// Whether the folder a pane's active tab shows has an enclosing folder.
    public func canGoUp(pane: Int) -> Bool {
        guard layout.panes.indices.contains(pane) else { return false }
        return !content(of: layout.panes[pane].activeTabID).ancestry.isEmpty
    }

    /// Reads an item, for example one dropped or pasted from another app.
    public func item(at id: FileItem.ID) async throws -> FileItem {
        try await fileSystem.item(at: id)
    }

    /// Empties the clipboard of every window without pasting, so cut items show undimmed,
    /// as the iPhone's paste bar does (ADR 0132).
    public func emptyClipboard() {
        clipboard = nil
    }

    /// Forgets the last failure, once the window has shown it.
    public func clearFailure() {
        failure = nil
        itemsWithoutTrash = []
    }

    /// Gives a pane the focus.
    public func focusPane(_ pane: Int) {
        layout.focusPane(at: pane)
    }
}
