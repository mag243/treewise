import QuickLook
import SwiftUI
import TreewiseCore
import TreewiseUI

/// The folder the browser shows: its path above its table, with Back, Forward
/// and Enclosing Folder; where the width is compact, as on the iPhone, Files' layout
/// instead (ADR 0132). Opening a folder goes into it; opening a file shows it in Quick Look.
struct FolderView: View {
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.locale) private var locale
    @Environment(\.supportsMultipleWindows) private var supportsMultipleWindows
    @Environment(\.openWindow) private var openWindow
    /// The file Quick Look shows, if any.
    @State private var previewed: URL?
    /// Whether the user is selecting, when a tap selects instead of opening (ADR 0124).
    @State private var isSelecting = false
    /// The name overview shown, if any (ADR 0129).
    @State private var review: NameReviewShown?
    /// The name asked for, if any: a rename, or a new folder's (ADR 0130).
    @State private var naming: NameSheetRequest?
    /// The folder asked for to move or copy items to, if any (ADR 0132).
    @State private var movingTo: MoveToRequest?
    /// The items offered to the share sheet, if any (ADR 0132).
    @State private var sharing: ShareRequest?
    /// The items Info shows, if any (ADR 0210).
    @State private var info: InfoRequest?
    /// The items the user is asked to delete for good; empty while not asked (ADR 0128).
    @State private var deleting: [FileItem] = []
    /// What Folder Structure ▸ asked for, if anything (ADR 0091).
    @State private var structureAsked = FolderStructureAsked()
    /// What shows of a search besides its results (ADR 0212).
    @State private var searchShown = SearchShown()

    let browser: BrowserState
    let settings: BrowserSettings
    let locations: Locations
    let window: BrowserWindow

    private var conflicts: ConflictQuestions { window.conflicts }
    private var undoManager: UndoManager { locations.undo.manager }

    private var tab: TabModel { browser.layout.focusedPane.activeTab }
    private var content: TreewiseUI.TabContent { browser.content(of: tab.id) }
    private var items: [FileItem] { browser.visibleItems(of: tab.id) }

    var body: some View {
        // Sorted once for everything that shows them: a search may give thousands.
        let items = items
        withSheets(folder(showing: items), for: items)
    }

    /// The folder's list with its bars and toolbar.
    private func folder(showing items: [FileItem]) -> some View {
        rows(of: items)
            .navigationTitle(isSelecting ? selectedTitle : title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbar(for: items) }
            .modifier(EnclosingFolderButton.TitleMenu(browser: browser, isShown: isCompact))
            // The enclosing folder takes the back button's place below a location's top, as
            // the button that selects every item does while the user selects.
            .navigationBarBackButtonHidden(
                isCompact
                    && (isSelecting || !EnclosingFolderButton.enclosing(in: browser).isEmpty)
            )
            .modifier(
                FolderSearch(
                    browser: browser, tab: tab, folderName: title, isCompact: isCompact,
                    findRequests: window.findRequests,
                    isSmall: !window.showsSidebar && browser.clipboard != nil, shown: $searchShown)
            )
            .refreshable { await browser.refresh(pane: 0) }
            .onChange(of: isPresenting, initial: true) { window.isFolderPresenting = isPresenting }
            .onChange(of: window.newFolderRequests) { actions.newFolder() }
            .onChange(of: tab.folder) { isSelecting = false }
            .onChange(of: isSelecting) {
                if !isSelecting { browser.setSelection([], in: tab.id) }
            }
            .safeAreaInset(edge: .bottom) {
                ProgressBar(browser: browser, isAsking: conflicts.question != nil)
            }
    }

    /// The list, under the bars above it.
    private func rows(of items: [FileItem]) -> some View {
        VStack(spacing: 0) {
            if !isCompact {
                PathBar(browser: browser, folder: tab.folder, drops: drops)
                Divider()
            }
            if searchShown.showsBar || content.search.isActive {
                SearchBar(
                    browser: browser, tab: tab.id, results: items.count, isCompact: isCompact,
                    showFilters: { searchShown.showsFilters = true },
                    find: { window.findRequests += 1 })
            }
            TemplateBar(
                browser: browser, folder: barFolder, items: barFolder == nil ? [] : items,
                undoManager: undoManager,
                ask: { structureAsked.ask($0, browser: browser) })
            list(of: items)
                .allowsHitTesting(!isReading)
                .overlay { placeholder(isEmpty: items.isEmpty) }
            SearchGoesOn(window: window, browser: browser, tab: tab.id)
        }
    }

    /// `folder` with what opens over it: Quick Look, the sheets and the alerts.
    private func withSheets(_ folder: some View, for items: [FileItem]) -> some View {
        folder
            .quickLookPreview($previewed, in: previewed == nil ? [] : previewable(items))
            .onChange(of: browser.renameRequest, initial: true) { askNameForRenameRequest() }
            .sheet(item: $naming) { request in
                NameSheet(
                    request: request, browser: browser, undoManager: undoManager,
                    openOverview: { actions.suggestNames(for: [$0]) })
            }
            .sheet(item: $movingTo) { request in
                MoveToSheet(request: request, browser: browser, drops: drops)
            }
            .sheet(item: Bindable(window).goingToFolder) { search in
                GoToFolderSheet(browser: browser, search: search)
            }
            .sheet(item: $sharing) { request in
                ShareSheet(request: request)
                    .presentationDetents([.medium, .large])
            }
            .modifier(
                FolderStructureSheets(
                    asked: structureAsked, browser: browser, undoManager: undoManager,
                    folders: items.filter { $0.kind == .folder }.map(\.id))
            )
            .sheet(item: conflictAsked) { question in
                ConflictSheet(questions: conflicts, name: question.name)
            }
            .modifier(
                PermanentDeleteAlert(
                    browser: browser, failureText: failureText,
                    isCovered: structureAsked.isCovering, deleting: $deleting)
            )
            .fullScreenCover(item: $review) { shown in
                NameReviewSheet(
                    model: shown.model, browser: browser, settings: settings,
                    undoManager: undoManager)
            }
    }

    /// The folder the template bar looks at: the one shown, unless a search shows others.
    private var barFolder: FileItem? {
        content.search.isActive || isReading || !browser.canAddItems ? nil : content.folder
    }

    private var drops: ItemDrops {
        ItemDrops(
            browser: browser, locations: locations, window: window, undoManager: undoManager)
    }

    private var actions: ItemActions {
        ItemActions(
            browser: browser, conflicts: conflicts, undoManager: undoManager, open: open,
            suggestNames: suggestNames, askName: { naming = $0 },
            moveTo: { movingTo = $0 },
            share: isCompact ? { sharing = ShareRequest(items: $0) } : nil,
            goToFolder: { window.goToFolder() },
            info: { info = InfoRequest(items: $0) },
            openInNewWindow: supportsMultipleWindows ? { openInNewWindow($0) } : nil,
            showInEnclosingFolder: content.showsResults ? { showInEnclosingFolder($0) } : nil,
            folderStructure: { structureAsked.ask($0, browser: browser) })
    }

    /// The sheet closes by its buttons alone, which answer.
    private var conflictAsked: Binding<ConflictQuestions.Question?> {
        Binding(get: { conflicts.question }, set: { _ in })
    }

    /// Why the last operation failed, as the Mac says it.
    private var failureText: String {
        browser.failure.map { FailureMessage.text(for: $0, locale: locale) } ?? ""
    }

    private func list(of items: [FileItem]) -> some View {
        FolderTable(
            browser: browser, items: items, folder: content.folder, opened: tab.folder,
            showsResults: content.showsResults, settings: settings,
            actions: actions, drops: drops, isCompact: isCompact,
            isSelecting: $isSelecting, info: $info, isPresenting: window.isPresenting,
            find: { window.findRequests += 1 },
            touched: { if searchShown.showsBar { searchShown.isLeft = true } },
            toggleSidebar: {
                window.columnVisibility =
                    window.columnVisibility == .detailOnly ? .all : .detailOnly
            })
    }

    /// Whether the folder view shows a sheet, an alert or Quick Look (ADR 0135).
    private var isPresenting: Bool {
        naming != nil || review != nil || movingTo != nil || sharing != nil || info != nil
            || previewed != nil || browser.failure != nil || !deleting.isEmpty
            || searchShown.showsFilters || structureAsked.isPresenting
    }

    /// Whether the width is compact, as on the iPhone (ADR 0132).
    private var isCompact: Bool { sizeClass == .compact }

    /// Whether the folder just opened is still being read; the list then still holds the
    /// folder left (ADR 0121).
    private var isReading: Bool { browser.isReading(tab.id) }

    /// How many of the items shown are selected, while the user selects: a search may hide
    /// some, which no command acts on.
    private var selectedTitle: String {
        String(localized: "\(browser.selectedItems.count) Selected")
    }

    /// The folder's name, from the path while it is being read.
    private var title: String {
        isReading ? PathBar.name(of: tab.folder, in: browser) : content.folder?.name ?? ""
    }

    @ViewBuilder private func placeholder(isEmpty: Bool) -> some View {
        if browser.isReadingSlowly(tab.id) {
            ReadingPlaceholder(name: title)
        } else if isReading {
            EmptyView()
        } else if let failure = content.failure {
            ContentUnavailableView(
                FailureMessage.text(for: failure, locale: locale),
                systemImage: "exclamationmark.triangle")
        } else if isEmpty, content.folder != nil, !content.isSearching {
            ContentUnavailableView(
                ListPlaceholder.text(
                    query: content.query.trimmingCharacters(in: .whitespaces),
                    hasFilters: content.search.hasFilters, locale: locale),
                systemImage: content.search.isActive ? "magnifyingglass" : "folder")
        }
    }

    @ToolbarContentBuilder
    private func toolbar(for items: [FileItem]) -> some ToolbarContent {
        if isCompact {
            CompactFolderToolbar(
                window: window, browser: browser, settings: settings, undo: locations.undo,
                actions: actions,
                items: items, isSelecting: $isSelecting)
        } else {
            RegularFolderToolbar(
                window: window, browser: browser, settings: settings, undo: locations.undo,
                actions: actions,
                items: items, isSelecting: $isSelecting)
        }
    }

    /// Opens `folder` in a new window, with this window's sort order and view (ADR 0134).
    private func openInNewWindow(_ folder: FileItem) {
        openWindow(
            value: WindowRequest(showing: browser.snapshot.showing(folder.id)))
    }

    private func showInEnclosingFolder(_ item: FileItem) {
        Task { await browser.showInFolder(item, pane: 0) }
    }

    /// The files of the folder, for Quick Look to page through.
    private func previewable(_ items: [FileItem]) -> [URL] {
        items.filter { !$0.isContainer }.map { URL(fileURLWithPath: $0.id.rawValue) }
    }

    private func open(_ item: FileItem) {
        if item.isContainer {
            Task { await browser.navigate(pane: 0, to: item.id) }
        } else {
            previewed = URL(fileURLWithPath: item.id.rawValue)
        }
    }

    /// Asks for the name of the item `BrowserState.renameRequest` names, found among all
    /// the folder's items, as a search may hide it.
    private func askNameForRenameRequest() {
        guard let item = browser.renameTarget else { return }
        naming = NameSheetRequest(
            purpose: .rename(item), name: item.name, suggests: browser.renameSuggests)
        browser.renameRequest = nil
        browser.renameSuggests = false
    }

    /// Opens the name overview of the selection, of the folder's files, or of the folder's
    /// files by example of the selection.
    private func suggestNames(_ asked: NamesAskedFor) {
        Task {
            // The folder's settings may have changed on another device (ADR 0144).
            await IPadSync.refresh()
            let host = NameServices.moduleHost
            let store = NameServices.folderSettings
            let made: NameReviewModel? =
                switch asked {
                case .selection: await browser.makeNameReview(host: host, store: store)
                case .wholeFolder: await browser.makeFolderNameReview(host: host, store: store)
                case .byExample: await browser.makeExampleNameReview(host: host, store: store)
                }
            guard let made else { return }
            review = NameReviewShown(model: made)
            await made.start()
        }
    }
}
