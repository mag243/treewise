import SwiftUI
import TreewiseCore
import TreewiseFileSystem
import TreewiseUI
import UniformTypeIdentifiers

/// The sidebar: the added folders, the one holding the folder shown selected,
/// with Add Location and Remove Location, and greyed below them the folders that
/// could not be reached, to connect again (ADR 0111).
struct LocationsSidebar: View {
    /// Below this many locations, the sidebar says that one top folder is enough.
    private static let locationsBeforeHint = 2
    /// How long the folders stay after the field is left with nothing typed: about a double
    /// tap's time, so the list does not change under the tap that left it.
    private static let goingStays = Duration.milliseconds(350)

    @Environment(\.horizontalSizeClass) private var sizeClass
    let locations: Locations
    let window: BrowserWindow
    let addLocation: () -> Void
    let reconnect: (Bookmark) -> Void
    /// Opens Settings (ADR 0130).
    let showSettings: () -> Void
    /// Shows the folder chosen, where the sidebar is a screen of its own (ADR 0132).
    var showFolder: () -> Void = {}
    /// Go to Folder in the field at the top, while it is used (ADR 0213).
    @State private var goingTo: GoToFolderSearch?
    @State private var isFieldInUse = false

    var body: some View {
        List(selection: selection) {
            if let browser = window.browser {
                goToFolderField
                if let goingTo {
                    GoToFolderResults(
                        model: goingTo.model, settings: browser.settings, open: open)
                }
            }
            if goingTo == nil { places }
        }
        .modifier(FolderMarksLookedAt(model: goingTo?.model))
        .task(id: isFieldInUse) { await followFocus() }
        .onChange(of: window.goToFolderRequests) {
            // The folders first: taking the row that has the keyboard out of the list takes
            // the keyboard along.
            startGoing()
            Task { isFieldInUse = true }
        }
        .onDisappear(perform: endGoing)
        .task(id: favorites) { NameServices.folderPatterns.look(at: favorites) }
        // The UI tests find the sidebar by it (ADR 0114).
        .accessibilityIdentifier("locations")
        .navigationTitle(title)
        // A screen of its own where the width is compact, titled as Files is (ADR 0132).
        .navigationBarTitleDisplayMode(
            goingTo != nil ? .inline : sizeClass == .compact ? .large : .automatic
        )
        .toolbar { toolbar }
        .safeAreaInset(edge: .bottom) {
            // Beside the folder, the folder shows it.
            if sizeClass == .compact, let browser = window.browser {
                ProgressBar(browser: browser, isAsking: window.conflicts.question != nil)
            }
        }
    }

    @ViewBuilder private var places: some View {
        if let browser = window.browser, let drops {
            FavoritesSection(browser: browser, drops: drops)
        }
        Section {
            ForEach(window.browser?.locations ?? []) { location in
                Label(location.name, systemImage: ItemSymbol.name(for: location))
                    .tag(location.id)
                    .contextMenu {
                        Button {
                            Task { await locations.rename(location, in: window) }
                        } label: {
                            Label("Rename Location…", systemImage: "pencil")
                        }
                        removeButton(location)
                    }
                    .swipeActions {
                        removeButton(location)
                    }
                    .modifier(LocationDrop(location: location, drops: drops))
            }
            ForEach(locations.unavailable) { bookmark in
                unavailableRow(bookmark)
            }
        } header: {
            Text("Locations")
        } footer: {
            if shownLocations < Self.locationsBeforeHint, DeviceKind.isPhone {
                Text(
                    "Add the top of iCloud Drive, On My iPhone or a drive: everything below it comes along."
                )
            } else if shownLocations < Self.locationsBeforeHint {
                Text(
                    "Add the top of iCloud Drive, On My iPad or a drive: everything below it comes along."
                )
            }
        }
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        if goingTo != nil {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel", action: endGoing)
            }
        } else {
            ToolbarItem(placement: .primaryAction) {
                Button(action: addLocation) {
                    Label("Add Location", systemImage: "plus")
                }
            }
            ToolbarItem(placement: .topBarLeading) {
                Button(action: showSettings) {
                    Label("Settings", systemImage: "gearshape")
                }
                // The UI tests find it by it.
                .accessibilityIdentifier("settings")
            }
        }
    }

    // MARK: - Go to Folder

    private var title: Text {
        goingTo != nil && sizeClass == .compact
            ? Text("Go to Folder") : Text(verbatim: "Treewise")
    }

    private var goToFolderField: some View {
        Section {
            GoToFolderField(
                text: Binding(
                    get: { goingTo?.model.text ?? "" }, set: { goingTo?.model.text = $0 }),
                isInUse: $isFieldInUse,
                moveMark: { goingTo?.model.moveMark(by: $0) }, open: openMarked,
                cancel: endGoing
            )
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
        }
    }

    /// Lists folders once the field is used, and the favorites and locations again when it is
    /// left with nothing typed, as for the folder beside it.
    private func followFocus() async {
        if isFieldInUse { return startGoing() }
        guard goingTo != nil else { return }
        try? await Task.sleep(for: Self.goingStays)
        guard !Task.isCancelled, goingTo?.model.text.isEmpty == true else { return }
        endGoing()
    }

    private func startGoing() {
        guard goingTo == nil else { return }
        let search = window.makeGoToFolder?("")
        goingTo = search
        Task { await search?.run() }
    }

    private func endGoing() {
        goingTo?.end()
        goingTo = nil
        isFieldInUse = false
    }

    private func openMarked() {
        Task {
            if let row = await goingTo?.model.chosenRow() { open(row.id) }
        }
    }

    private func open(_ folder: FileItem.ID) {
        endGoing()
        showFolder()
        Task { await window.browser?.navigate(pane: 0, to: folder) }
    }

    /// The favorites, looked at for their marks (ADR 0210).
    private var favorites: [FileItem.ID] { window.browser?.favorites.map(\.id) ?? [] }

    private var drops: ItemDrops? {
        window.browser.map {
            ItemDrops(
                browser: $0, locations: locations, window: window,
                undoManager: locations.undo.manager)
        }
    }

    private var shownLocations: Int {
        (window.browser?.locations.count ?? 0) + locations.unavailable.count
    }

    /// A folder that could not be reached: greyed, connected again by a tap or its menu.
    private func unavailableRow(_ bookmark: Bookmark) -> some View {
        Button {
            reconnect(bookmark)
        } label: {
            Label {
                Text(verbatim: bookmark.name ?? String(localized: "Unavailable Folder"))
            } icon: {
                Image(systemName: "folder.badge.questionmark")
            }
        }
        .foregroundStyle(.secondary)
        .accessibilityHint(Text("Not available. Tap to connect it again."))
        .contextMenu {
            Button {
                reconnect(bookmark)
            } label: {
                Label("Reconnect…", systemImage: "arrow.triangle.2.circlepath")
            }
            Button(role: .destructive) {
                Task { await locations.forget(bookmark) }
            } label: {
                Label("Remove Location", systemImage: "minus.circle")
            }
        }
    }

    private func removeButton(_ location: FileItem) -> some View {
        Button(role: .destructive) {
            Task { await locations.remove(location) }
        } label: {
            Label("Remove Location", systemImage: "minus.circle")
        }
    }

    /// The favorite shown, else the location the folder shown is in; choosing one shows it.
    private var selection: Binding<FileItem.ID?> {
        Binding(
            get: {
                // As the screen shown it has none: a row chosen would keep the folder open. Nor
                // has Go to Folder's list, which marks the folder Return opens.
                guard goingTo == nil, let browser = window.browser,
                    !(window.isCompact && window.showsSidebar)
                else { return nil }
                let folder = browser.layout.focusedPane.activeTab.folder
                return browser.isFavorite(folder) ? folder : browser.locationShown(in: 0)
            },
            set: { location in
                guard let location, let browser = window.browser else { return }
                showFolder()
                Task { await browser.navigate(pane: 0, to: location) }
            })
    }
}

/// A location that takes items dragged inside Treewise, checked as they land (ADR 0047).
private struct LocationDrop: ViewModifier {
    let location: FileItem
    let drops: ItemDrops?

    func body(content: Content) -> some View {
        if let drops {
            content.takesDrops(on: location, with: drops)
        } else {
            content
        }
    }
}
