import Foundation
import TreewiseCore
import TreewiseFileSystem
import TreewiseModuleXPC
import TreewiseUI

/// What the app shares across its windows, made here once: the settings, the clipboard
/// (ADR 0037), the folders each window's operations changed (ADR 0112), the git state of
/// the folders shown (ADR 0149), the updater (ADR 0032), the windows and their tabs, the connection to the
/// add-ons' service and the folder settings it keeps (ADR 0057), what add-ons found in
/// contents (ADR 0059), the icon view's thumbnails (ADR 0025), and which programs of the user's commands are found (ADR 0155).
@MainActor
enum AppServices {
    static let settings: BrowserSettings = {
        let settings = BrowserSettings(store: LaunchOptions.settingsStore)
        LaunchOptions.takeOverSyncedCommand(in: settings)
        return settings
    }()
    /// Treewise as the Mac's file viewer, and where folders from outside open (ADR 0177).
    static let fileViewer = LaunchOptions.fileViewer
    static let clipboard = SharedClipboard()
    static let folderChanges = FolderChanges()
    /// The git state of the folders every window shows (ADR 0149).
    static let gitStatus = GitStatusModel(
        reader: GitStatusReader(), isEnabled: settings.showsGitStatus)
    /// Reads an item's history, and follows its repository for the history windows and
    /// the details pane (ADR 0153); made for each, so a git installed since is used.
    static var gitHistory: GitHistoryReader { GitHistoryReader() }
    static var gitWatcher: GitStatusReader { GitStatusReader() }
    /// Finds folders for Go to Folder (ADR 0205): through Spotlight, or by looking where the
    /// app is confined to folders Spotlight does not know.
    static let folderFinder: any FolderFinding = {
        if let boundary = LaunchOptions.boundary { return WalkedFolders(roots: boundary) }
        let reader = LocalFileSystem(locations: LaunchOptions.locations)
        return SpotlightFolders(locations: LaunchOptions.locations) {
            let locations = (try? await reader.locations()) ?? []
            return locations.filter { $0.kind == .cloud }.map(\.id.rawValue)
        }
    }()
    static let updater = AppUpdater()
    static let windows = WindowTabs()
    /// One connection to the add-ons' service, for every review and template.
    static let moduleHost = XPCModuleHost()
    static let folderSettings = FolderSettingsStore(
        directory: LaunchOptions.folderSettingsDirectory)
    /// The patterns kept for the folders every window shows (ADR 0195).
    static let folderPatterns = FolderPatterns(
        store: folderSettings, templates: { FolderTemplatesService.templates.templates })
    static let thumbnails = ThumbnailCache()
    /// What add-ons found in files' contents, kept for this build (ADR 0059).
    static let contentValues = LaunchOptions.contentValues
    /// Which programs of the user's commands the user's shell does not find (ADR 0155).
    static let commandAvailability = CommandAvailability { await ProgramFinder().found($0) }
    /// Folder settings, saved patterns and templates in sync through the cloud drives
    /// (ADR 0144).
    static let sync = SyncController(
        settings: settings,
        session: SyncSession(
            sync: SettingsSync(
                device: SyncDevice.load(
                    from: LaunchOptions.folderSettingsDirectory,
                    name: Host.current().localizedName ?? "Mac")),
            folders: folderSettings, templates: FolderTemplatesService.store),
        conflicts: SyncConflictStore(directory: LaunchOptions.folderSettingsDirectory))
}
