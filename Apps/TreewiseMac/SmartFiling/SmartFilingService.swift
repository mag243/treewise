import AppKit
import TreewiseCore
import TreewiseFileSystem
import TreewiseUI

/// What every window shares of filing (ADR 0185 to ADR 0189): the folders Treewise learns
/// from and watches, read in the background while an add-on for filing is on and may work.
@MainActor
final class SmartFilingService {
    static let shared = SmartFilingService()
    /// The symbol of the File command.
    nonisolated static let symbol = "tray.and.arrow.down"
    /// What Smart Filing reads and keeps, on the website's privacy page: one text for the app
    /// and the site (ADR 0187).
    nonisolated static let moreAbout = URL(
        string: "https://treewise.m-domain.me/privacy.html#smart-filing")

    /// Opens what Smart Filing reads and keeps in the browser.
    static func showMoreAbout() {
        if let moreAbout { NSWorkspace.shared.open(moreAbout) }
    }

    /// The proposals, the folders learned from and those watched.
    let keeper: SmartFilingKeeper
    /// The refreshes asked for, a burst of them done as one more.
    private lazy var refreshes = CoalescedWork { [keeper] in await keeper.refresh() }

    private init() {
        let directory = LaunchOptions.folderSettingsDirectory
        keeper = SmartFilingKeeper(
            dependencies: SmartFilingDependencies(
                host: AppServices.moduleHost,
                isOn: { AppServices.settings.addOns.isOn($0) },
                licence: {
                    LaunchOptions.licenceKeeper(for: AppServices.settings).context()
                },
                folders: AppServices.folderSettings,
                store: SmartFilingStore(
                    directory: directory.appendingPathComponent("Smart Filing", isDirectory: true)),
                watched: WatchedFolderStore(directory: directory),
                fileSystem: LocalFileSystem(locations: LaunchOptions.locations),
                changes: FolderTreeWatcher(), templates: FolderTemplatesService.store,
                deviceName: Host.current().localizedName ?? "Mac"))
    }

    /// Starts filing, and follows what decides whether it works: the add-ons turned on or
    /// off, and drives that come back.
    func start() {
        Observing.follow(self) { service in
            _ = AppServices.settings.addOns
            service.refresh()
        }
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(driveCame), name: NSWorkspace.didMountNotification,
            object: nil)
    }

    /// Looks again whether filing works and which folders it is about, as after a licence key
    /// was entered or settings came from another device.
    func refresh() {
        Task { await refreshes.request() }
    }

    @objc private func driveCame() { refresh() }

    /// A bar on the proposals, for a pane of `browser`.
    func bar(for browser: BrowserState) -> SmartFilingBarModel {
        SmartFilingBarModel(keeper: keeper) { [weak browser] items, destination in
            guard let browser else { return SmartFilingNaming([:]) }
            return await browser.namingWhenFiled(
                items, in: destination, host: AppServices.moduleHost,
                store: AppServices.folderSettings)
        }
    }

    /// Moves files to their folders, with one Undo, and asks where a name is taken.
    func file(_ moves: [SmartFilingMove], in browser: BrowserState) async {
        let result = await browser.file(
            moves, resolver: AlertConflictResolver.make(), undoManager: SharedUndo.manager,
            giving: AppServices.folderSettings,
            catalog: Set(FolderTemplatesService.addOnNames.keys))
        // A folder made from a template follows it, without a copy of its pattern (ADR 0198).
        await AppServices.folderSettings.dropCopies(of: FolderTemplatesService.templates.templates)
        // The proposals of files that are gone go with them, without waiting for the disk.
        if result != nil { refresh() }
    }

    /// Asks for a folder in macOS's own panel, as a sheet on `window`.
    static func chooseFolder(
        on window: NSWindow, then choose: @escaping @MainActor (FileItem.ID) -> Void
    ) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.directoryURL = LaunchOptions.homeFolder
        panel.prompt = String(localized: "Choose")
        panel.beginSheetModal(for: window) { response in
            guard response == .OK, let url = panel.url else { return }
            let id = FileItem.ID(url.standardizedFileURL.path)
            // After the panel's sheet has gone, so what follows can show as a sheet itself.
            DispatchQueue.main.async { MainActor.assumeIsolated { choose(id) } }
        }
    }
}
