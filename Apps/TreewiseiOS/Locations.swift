import Foundation
import Observation
import TreewiseCore
import TreewiseFileSystem
import TreewiseUI
import os

/// The folders the user added and every window's browser over them (ADR 0045, 0134).
/// A browser's provider is confined to the added folders, so adding or removing one
/// makes every window a new browser, at the folder the old one showed when it is still
/// reachable. The clipboard and undo are shared by every window.
@MainActor
@Observable
final class Locations {
    private static let logger = Logger(subsystem: LogSubsystem.name, category: "locations")
    /// The setting that keeps which bookmark is the sample files' (ADR 0178).
    private static let samplesKey = "sampleFilesLocation"
    /// The file in Application Support that keeps the bookmarks.
    private static let bookmarksFile = "Treewise/Locations.json"

    /// The windows shown, by the identity of their `WindowRequest`; a view observes its
    /// window itself, which it may ask for while it draws.
    @ObservationIgnored private var windows: [UUID: BrowserWindow] = [:]
    /// Whether the saved folders were resolved, so the empty state is not
    /// shown for a moment at launch.
    private(set) var isLoaded = false
    /// The added folders that could not be reached at launch, such as one on a drive
    /// that is not attached, to connect again (ADR 0111).
    private(set) var unavailable: [Bookmark] = []
    /// Whether the sample files are offered (ADR 0178): while their location is not in the
    /// list, or their folder is gone, as after it is deleted in the Files app.
    private(set) var offersSamples = false
    /// Whether the sample files are being made, so a second tap makes no second tree.
    @ObservationIgnored private var isAddingSamples = false
    /// The app's one undo history (ADR 0047).
    let undo = SharedUndo()

    let settings: BrowserSettings
    @ObservationIgnored private let added: AddedFolders
    /// A UI test's run, whose bookmarks and settings are its own (ADR 0114).
    @ObservationIgnored private let testRun: TestRun?
    /// Where the app keeps what it knows of itself; a UI test's run has its own.
    @ObservationIgnored private let defaults: UserDefaults
    /// Reads the added folders, to find the items a drag carries.
    @ObservationIgnored private var reader: LocalFileSystem?
    @ObservationIgnored private let clipboard = SharedClipboard()
    /// What is known of the folders in the cloud, shared by every window (ADR 0218).
    @ObservationIgnored private var catalogs: CloudCatalogs
    /// The added folders confined, for a window's browser; `nil` until they are read.
    @ObservationIgnored private var confined: LocalFileSystem.Locations?
    /// The first added folder, where a window opens that has nowhere else to go.
    @ObservationIgnored private var firstFolder: URL?
    /// Reads the saved folders once, for whichever window asks first.
    @ObservationIgnored private var loading: Task<Void, Never>?
    /// The window the user was last in, whose folder the next launch starts at.
    @ObservationIgnored private var lastActive: UUID?
    /// Whether the app is in front, so its folders may be watched (ADR 0120).
    private var isInFront = true

    init(testRun: TestRun? = .current) {
        let support =
            FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL.temporaryDirectory
        let file = testRun?.bookmarksFile ?? support.appendingPathComponent(Self.bookmarksFile)
        self.testRun = testRun
        catalogs = CloudCatalogs(in: testRun?.catalogsFolder ?? CatalogFile.standardFolder)
        defaults = testRun?.defaults ?? UserDefaults.standard
        settings = BrowserSettings(store: testRun?.defaults ?? UserDefaults.standard)
        added = AddedFolders(store: BookmarkStore(storage: FileBookmarkStorage(file: file)))
    }

    /// The window that `request` presents; made the first time it is asked for.
    func window(for request: WindowRequest) -> BrowserWindow {
        if let window = windows[request.id] { return window }
        let window = BrowserWindow(opening: request.opening)
        window.makeGoToFolder = { [weak self, weak window] text in
            guard let reader = self?.reader, let browser = window?.browser else { return nil }
            return GoToFolderSearch(browser: browser, reader: reader, text: text)
        }
        windows[request.id] = window
        return window
    }

    /// Resolves the saved folders, once, and gives the window of `request` its browser.
    func open(_ request: WindowRequest) async {
        if loading == nil {
            loading = Task { await load() }
        }
        await loading?.value
        let window = window(for: request)
        guard window.browser == nil else { return }
        await rebuild(window)
    }

    /// Forgets a window the user closed; its browser stops watching, and an operation that
    /// asks something there stops.
    func close(_ request: WindowRequest) {
        let window = windows.removeValue(forKey: request.id)
        window?.browser?.stop()
        window?.conflicts.close()
        if lastActive == request.id { lastActive = nil }
    }

    /// Notes the window the user is in, whose folder the next launch starts at.
    func activate(_ request: WindowRequest) {
        lastActive = request.id
    }

    /// Stops watching every window's folders while the app is in the background
    /// (ADR 0120).
    func pauseWatching() {
        isInFront = false
        for window in windows.values { window.browser?.pauseWatching() }
        catalogs.keepBeforeStopping()
        goOnWithTransfers()
        CloudTest.shared.pause()
    }

    /// Reads every window's folders again and watches them again (ADR 0120), until the app
    /// leaves the front once more.
    func resumeWatching() {
        isInFront = true
        CloudTest.shared.resume()
        Task {
            for window in windows.values where isInFront {
                await window.browser?.resumeWatching()
            }
            await refreshSamplesOffer()
            if isInFront { await IPadSync.resume() }
        }
    }

    private func load() async {
        try? testRun?.removeAskedFolder()
        testRun?.removeEarlierSamples()
        await added.load()
        await addFixtureIfEmpty()
        unavailable = await added.unavailable()
        await readFolders()
        isLoaded = true
    }

    /// Puts a folder the user picked in the place of one that could not be reached,
    /// and shows it.
    func reconnect(_ bookmark: Bookmark, to url: URL, in window: BrowserWindow) async {
        do {
            try await added.reconnect(bookmark, to: url)
        } catch {
            Self.logger.error("Folder not reconnected: \(error.localizedDescription)")
            window.addFailure = error.localizedDescription
            return
        }
        unavailable = await added.unavailable()
        await rebuildAll()
        await window.browser?.navigate(pane: 0, to: FileItem.ID(url.standardizedFileURL.path))
    }

    /// Forgets a folder that could not be reached.
    func forget(_ bookmark: Bookmark) async {
        await added.forget(bookmark)
        unavailable = await added.unavailable()
        if unavailable.isEmpty { catalogs.forgetOthers() }
    }

    /// Adds a folder the user picked and shows it.
    func add(_ url: URL, in window: BrowserWindow) async {
        do {
            try await added.add(url)
        } catch {
            Self.logger.error("Folder not added: \(error.localizedDescription)")
            window.addFailure = error.localizedDescription
            return
        }
        await rebuildAll()
        await window.browser?.navigate(pane: 0, to: FileItem.ID(url.standardizedFileURL.path))
        if LocationLabel.isMachineMade(url.lastPathComponent) {
            window.naming = LocationNaming(folder: url, label: "")
        }
    }

    /// Asks in `window` for a location's name, filled with the name the user gave it.
    func rename(_ location: FileItem, in window: BrowserWindow) async {
        let url = URL(fileURLWithPath: location.id.rawValue)
        window.naming = LocationNaming(
            folder: url, label: await added.bookmark(of: url)?.label ?? "")
    }

    /// Gives a location the name typed; an empty name gives the folder its own name
    /// back (ADR 0119).
    func name(_ naming: LocationNaming) async {
        await added.setLabel(LocationLabel.cleaned(naming.label), of: naming.folder)
        await rebuildAll()
    }

    /// Where the sample files are (ADR 0178): in the app's Documents folder, which the
    /// Files app shows as Treewise; in a UI test's run, in the run's own folder.
    private var samplesFolder: URL {
        let documents =
            testRun?.samplesParent
            ?? FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? URL.temporaryDirectory
        return documents.appendingPathComponent(SampleTree.folderName, isDirectory: true)
    }

    /// Makes the sample files where their folder is missing or empty, adds the folder as a
    /// location unless it is one, and shows it (ADR 0178).
    func addSamples(in window: BrowserWindow) async {
        guard !isAddingSamples else { return }
        isAddingSamples = true
        defer { isAddingSamples = false }
        let folder = samplesFolder
        let language = Bundle.main.preferredLocalizations.first ?? "en"
        do {
            // Drawing the photos takes a moment, so it is kept off the main actor.
            _ = try await Task.detached {
                try SampleTree(language: language).make(at: folder)
            }.value
            // A folder made anew takes the place of the bookmark of the one that went, so
            // it stays one location.
            let id = try await added.add(
                folder, inPlaceOf: defaults.string(forKey: Self.samplesKey).flatMap(UUID.init))
            defaults.set(id?.uuidString, forKey: Self.samplesKey)
        } catch {
            Self.logger.error("Sample files not added: \(error.localizedDescription)")
            window.addFailure = error.localizedDescription
            return
        }
        unavailable = await added.unavailable()
        await rebuildAll()
        await window.browser?.navigate(pane: 0, to: FileItem.ID(folder.standardizedFileURL.path))
    }

    /// Looks whether the sample files are to be offered: their folder may have gone or come
    /// while the app was not in front.
    func refreshSamplesOffer() async {
        let folder = samplesFolder
        let path = folder.resolvingSymlinksInPath().path
        let isAdded = await added.folders().contains { $0.resolvingSymlinksInPath().path == path }
        let offers = !isAdded || !FileManager.default.fileExists(atPath: folder.path)
        if offers != offersSamples { offersSamples = offers }
    }

    /// Forgets an added folder; every window showing it moves away from it.
    func remove(_ location: FileItem) async {
        await added.remove(URL(fileURLWithPath: location.id.rawValue))
        await rebuildAll()
        catalogs.forget(location.id)
    }

    /// Adds a UI test's fixture folders, its favorites and its recent targets, when its run
    /// has no locations yet (ADR 0114).
    private func addFixtureIfEmpty() async {
        guard let testRun, await added.folders().isEmpty, await added.unavailable().isEmpty,
            let folders = try? testRun.fixtureFolders()
        else { return }
        for folder in folders { try? await added.add(folder) }
        let favorites = testRun.fixtureFavorites()
        if !favorites.isEmpty {
            settings.favoriteFolders = favorites.map { FileItem.ID($0.standardizedFileURL.path) }
        }
        settings.recentTargets = RecentTargets(
            folders: testRun.fixtureRecentTargets().map {
                FileItem.ID($0.standardizedFileURL.path)
            })
    }

    /// The item at `id` in the added folders as it is now, if it is in them.
    func item(at id: FileItem.ID) -> FileItem? {
        try? reader?.currentItem(at: id)
    }

    /// Keeps the folder shown and the sort order of the window the user was last in, for
    /// the next launch and for a new window.
    func save() {
        let window = lastActive.flatMap { windows[$0] } ?? windows.values.first
        guard let browser = window?.browser else { return }
        settings.lastSession = SessionSnapshot(window: browser.snapshot)
    }

    /// The lists of the locations in the cloud, for Settings (ADR 0218).
    var cloudLists: [CloudCatalogs.List] { catalogs.lists }

    /// Reads the added folders and confines a provider to them.
    private func readFolders() async {
        let folders = await added.folders()
        var labels: [URL: String] = [:]
        for folder in folders {
            labels[folder] =
                await added.bookmark(of: folder)?.label ?? defaultLabel(of: folder)
        }
        let locations = LocalFileSystem.Locations.added(
            folders, home: URL.homeDirectory, labels: labels)
        confined = locations
        firstFolder = folders.first
        let reader = LocalFileSystem(locations: locations)
        self.reader = reader
        catalogs.follow(
            folders, labels: labels, isComplete: await added.unavailable().isEmpty,
            reader: reader)
        await IPadSync.start(settings: settings, folders: folders, names: labels)
        await refreshSamplesOffer()
    }

    /// Reads the added folders again and makes every window a new browser.
    private func rebuildAll() async {
        await readFolders()
        for window in windows.values { await rebuild(window) }
    }

    /// Makes `window` a browser over the added folders, at the folder its browser shows,
    /// or the one it opens at, or the last window's, when that is still reachable, else at
    /// the first added folder.
    private func rebuild(_ window: BrowserWindow) async {
        let previous = window.browser
        previous?.stop()
        guard let confined, let first = firstFolder, let reader else {
            window.browser = nil
            return
        }
        let isUsable = { (id: FileItem.ID) in (try? reader.currentItem(at: id)) != nil }
        let snapshot =
            previous?.snapshot ?? window.opening
            ?? settings.lastSession?.groups.first.map {
                $0.tabs[$0.selectedTab]
            }
        let files = FileOperationRunner(
            locations: confined, folderSettings: NameServices.folderSettings)
        let state = BrowserState(
            fileSystem: TestRun.slowFolder.map { SlowFolder(fileSystem: files, name: $0) }
                ?? files,
            watcher: DirectoryWatcher(), startFolder: FileItem.ID(first.standardizedFileURL.path),
            settings: settings, clipboard: clipboard)
        if let restored = snapshot?.restored(isUsable: isUsable) {
            state.restore(restored)
        }
        // A folder follows the pattern of the template it came from (ADR 0198).
        state.folderTemplates = NameServices.templates
        state.catalogs = catalogs.shared
        window.opening = nil
        window.browser = state
        await state.start()
    }
}

extension Locations {
    /// Lets copies and moves go on in the time the system gives an app that leaves the front;
    /// one that is paused does not ask for it.
    private func goOnWithTransfers() {
        let browsers = windows.values.compactMap(\.browser)
            .filter { $0.isTransferring && !$0.isPaused }
        guard !browsers.isEmpty else { return }
        BackgroundTime.use(for: "Copy") {
            for browser in browsers { await browser.transfersEnded() }
        }
    }

    /// The name of a location the user did not name, where its folder's own name says
    /// nothing (ADR 0119): On My iPad or On My iPhone, and Cloud for a folder named by a
    /// UUID; and the sample files' in the app's language (ADR 0178), as their folder has
    /// one name on disk.
    private func defaultLabel(of folder: URL) -> String? {
        if folder.resolvingSymlinksInPath().path == samplesFolder.resolvingSymlinksInPath().path {
            return String(localized: "Samples", comment: "The location of the sample files")
        }
        if LocalFileSystem.Locations.isOnMyDeviceFolder(folder) {
            return DeviceKind.isPhone
                ? String(
                    localized: "On My iPhone", comment: "The location of the iPhone's own files")
                : String(localized: "On My iPad", comment: "The location of the iPad's own files")
        }
        if LocationLabel.isMachineMade(folder.lastPathComponent) {
            return String(localized: "Cloud", comment: "A cloud location the user did not name")
        }
        return nil
    }
}
