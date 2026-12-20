import Foundation
import TreewiseCore
import TreewiseFileSystem
import TreewiseModuleInterface

/// What filing needs from outside (ADR 0189).
public struct SmartFilingDependencies: Sendable {
    let host: any AddOnHosting
    /// Whether an add-on is on in Settings.
    let isOn: @MainActor @Sendable (String) -> Bool
    let licence: @MainActor @Sendable () -> LicenceContext
    let folders: FolderSettingsStore
    let store: SmartFilingStore
    let watched: WatchedFolderStore
    let fileSystem: any FileSystemProviding
    let changes: any FolderTreeWatching
    let templates: any FolderTemplateStoring
    let readContents: SmartFilingReader.ReadContents
    /// The name of this device, shown on the user's others beside a folder pointed at here.
    let deviceName: String
    /// How long nothing must have changed in a folder before it is read again, so that a
    /// file being written, or many copied at once, are read once.
    let quietTime: Duration
    let now: @MainActor @Sendable () -> Date

    /// The quiet time unless a test needs none.
    public static let usualQuietTime = Duration.seconds(5)

    /// Creates the dependencies.
    public init(
        host: any AddOnHosting, isOn: @escaping @MainActor @Sendable (String) -> Bool,
        licence: @escaping @MainActor @Sendable () -> LicenceContext,
        folders: FolderSettingsStore, store: SmartFilingStore, watched: WatchedFolderStore,
        fileSystem: any FileSystemProviding, changes: any FolderTreeWatching,
        templates: any FolderTemplateStoring, deviceName: String,
        quietTime: Duration = usualQuietTime,
        readContents: @escaping SmartFilingReader.ReadContents = SmartFilingReader.readingAway,
        now: @escaping @MainActor @Sendable () -> Date = { Date() }
    ) {
        self.host = host
        self.isOn = isOn
        self.licence = licence
        self.folders = folders
        self.store = store
        self.watched = watched
        self.fileSystem = fileSystem
        self.changes = changes
        self.templates = templates
        self.readContents = readContents
        self.deviceName = deviceName
        self.quietTime = quietTime
        self.now = now
    }
}
