import AppKit
import TreewiseCore
import TreewiseFileSystem
import TreewiseUI

/// How the app was started. Both options confine the window to a boundary
/// (ADR 0019), so playtests and UI tests never show or touch the user's folders:
/// - `-TreewiseRoot <folder>`: the folder is home and boundary, without
///   Applications or volumes (UI tests).
/// - `-TreewiseSandbox <volume>:<volume>`: the sandbox volumes of
///   `tools/build.sh sandbox` are the boundary, and the locations while they
///   are mounted (ADR 0046), with home and Applications on the first.
/// Screenshots (ADR 0041) add `-TreewiseFreshSettings YES`,
/// `-TreewiseWindowSize <width>x<height>` and `-TreewiseAppearance light|dark`.
/// A Debug build takes `-TreewiseTrialStart yyyy-MM-dd`, to try a trial's days (ADR 0071),
/// and `-TreewiseOpenedLog <file>`, which UI tests give so a file Treewise would open in
/// another app is noted in the file instead, and no app starts on the Mac they run on, and
/// `-TreewiseCommandLog <file>`, so a user's command is noted there with its folder instead
/// of run in a terminal, and offered while confined (ADR 0155), and
/// `-TreewiseSyncedCommand "<name>: <command>"`, a command taken over as if through sync, so
/// it asks before it runs, and `-TreewiseFileViewerNames <bundle identifier>|none`, the app
/// that shows files after Treewise was chosen for it, so Treewise asks at launch (ADR 0177).
enum LaunchOptions {
    private static let rootArgument = "TreewiseRoot"
    private static let sandboxArgument = "TreewiseSandbox"
    private static let freshSettingsArgument = "TreewiseFreshSettings"
    private static let windowSizeArgument = "TreewiseWindowSize"
    private static let appearanceArgument = "TreewiseAppearance"
    private static let trialStartArgument = "TreewiseTrialStart"
    private static let openedLogArgument = "TreewiseOpenedLog"
    private static let commandLogArgument = "TreewiseCommandLog"
    private static let syncedCommandArgument = "TreewiseSyncedCommand"
    private static let fileViewerNamesArgument = "TreewiseFileViewerNames"
    /// The keychain service of the sandbox's licence dates, apart from the real ones.
    private static let sandboxKeychainService = KeychainStore.appService + ".sandbox"
    /// Where the demo tree has its home folder on the first sandbox volume.
    private static let sandboxHome = "Users/Home"
    /// The defaults suite of the sandbox's settings, apart from the real ones.
    private static let sandboxSettingsSuite = "me.m-domain.treewise.sandbox"
    /// The end of the name of a temporary folder of folder settings.
    private static let folderSettingsSuffix = "-folder-settings"
    /// The folder of the sandbox's folder settings, inside the real ones' folder.
    private static let sandboxFolderSettings = "Sandbox"

    /// The folder given with `-TreewiseRoot`, standardized, if any.
    static var root: URL? {
        UserDefaults.standard.string(forKey: rootArgument).map {
            URL(fileURLWithPath: $0).standardizedFileURL
        }
    }

    /// The volumes given with `-TreewiseSandbox`, if any.
    static var sandboxVolumes: [URL] {
        let paths =
            UserDefaults.standard.string(forKey: sandboxArgument)?.split(separator: ":") ?? []
        return paths.map { URL(fileURLWithPath: String($0)).standardizedFileURL }
    }

    /// Where the sidebar's folders and volumes come from, and the boundary.
    /// Where a run with `-TreewiseRoot` puts what would go to the Trash, so a
    /// UI test leaves the real Trash alone.
    private static func trashBeside(_ root: URL, _ file: URL) throws {
        let trash = root.appendingPathExtension("trash")
        try FileManager.default.createDirectory(at: trash, withIntermediateDirectories: true)
        try FileManager.default.moveItem(
            at: file, to: trash.appendingPathComponent(UUID().uuidString + file.lastPathComponent))
    }

    static var locations: LocalFileSystem.Locations {
        if let root {
            return LocalFileSystem.Locations(
                home: root, applications: root.appendingPathComponent("Applications"),
                mountedVolumes: { [] }, boundary: [root],
                moveToTrash: { file in try trashBeside(root, file) })
        }
        let volumes = sandboxVolumes
        guard let first = volumes.first else { return .system }
        return LocalFileSystem.Locations(
            home: first.appendingPathComponent(sandboxHome),
            applications: first.appendingPathComponent("Applications"),
            mountedVolumes: { LocalFileSystem.Locations.systemVolumes(among: volumes) },
            boundary: volumes)
    }

    /// The folders the window is confined to, or `nil` for the whole disk.
    static var boundary: [URL]? {
        locations.boundary
    }

    /// Whether this is a Release build running unconfined, as users run it:
    /// only then may Treewise update itself (ADR 0032) or offer to move to
    /// Applications (ADR 0034). Debug builds, UI tests and the sandbox never do.
    static var isUnconfinedRelease: Bool {
        #if DEBUG
            false
        #else
            boundary == nil
        #endif
    }

    /// The folder new tabs open at, and a new window unless the settings
    /// choose another start folder.
    static var homeFolder: URL {
        locations.home
    }

    /// The size of each new window's content, from `-TreewiseWindowSize
    /// 1280x800`, for screenshots of the same size every time (ADR 0041); such
    /// a window opens on the main display.
    static var windowSize: CGSize? {
        let parts =
            UserDefaults.standard.string(forKey: windowSizeArgument)?.split(separator: "x")
            .compactMap { Double($0) } ?? []
        guard parts.count == 2 else { return nil }
        return CGSize(width: parts[0], height: parts[1])
    }

    /// Whether this is a run for UI tests or screenshots, which opens its windows on the
    /// main display (`MainDisplayKeeper`).
    static var isTestRun: Bool {
        root != nil || windowSize != nil
    }

    /// Light or dark for Treewise whatever the system uses, from
    /// `-TreewiseAppearance light|dark`, for screenshots (ADR 0041).
    static var appearance: NSAppearance? {
        switch UserDefaults.standard.string(forKey: appearanceArgument) {
        case "light": NSAppearance(named: .aqua)
        case "dark": NSAppearance(named: .darkAqua)
        default: nil
        }
    }

    /// Where the settings are kept (ADR 0023): in memory for `-TreewiseRoot`
    /// and `-TreewiseFreshSettings`, so UI tests and screenshots start from the
    /// defaults; in a suite of their own for the sandbox; else in the standard
    /// defaults.
    @MainActor static let settingsStore: any SettingsStoring = {
        if root != nil || UserDefaults.standard.bool(forKey: freshSettingsArgument) {
            return MemorySettingsStore()
        }
        if !sandboxVolumes.isEmpty, let suite = UserDefaults(suiteName: sandboxSettingsSuite) {
            return suite
        }
        return UserDefaults.standard
    }()

    /// Treewise as the Mac's file viewer (ADR 0177). Only a run that keeps the user's own
    /// settings reads and writes the Mac's setting; UI tests, screenshots and the sandbox
    /// use a stand-in kept with their settings, so none of them changes which app shows
    /// files on the Mac it runs on.
    @MainActor static let fileViewer: FileViewerModel = {
        let own = Bundle.main.bundleIdentifier ?? ""
        // The Mac's own setting only beside the user's own settings.
        if settingsStore === UserDefaults.standard {
            return FileViewerModel(
                store: settingsStore, setting: SystemFileViewerSetting(), own: own)
        }
        let standIn = StandInFileViewerSetting(store: settingsStore)
        let model = FileViewerModel(store: settingsStore, setting: standIn, own: own)
        turnFileViewerOffOutside(model, standIn)
        return model
    }()

    /// Turns the file viewer on and then names the app given with
    /// `-TreewiseFileViewerNames <bundle identifier>`, or none for `none`, in the stand-in:
    /// a setting turned off outside Treewise, for the UI tests, in a Debug build only.
    @MainActor private static func turnFileViewerOffOutside(
        _ model: FileViewerModel, _ standIn: StandInFileViewerSetting
    ) {
        #if DEBUG
            guard let named = UserDefaults.standard.string(forKey: fileViewerNamesArgument)
            else { return }
            model.turnOn()
            _ = standIn.name(named == "none" ? nil : named)
        #endif
    }

    /// Where the licence dates are kept beside the settings (ADR 0071): as the settings
    /// are, in memory for UI tests and screenshots, apart for the sandbox, else in the
    /// keychain.
    @MainActor static let secureStore: any SecureValueStoring = {
        if root != nil || UserDefaults.standard.bool(forKey: freshSettingsArgument) {
            return MemorySecureStore()
        }
        if !sandboxVolumes.isEmpty { return KeychainStore(service: sandboxKeychainService) }
        return KeychainStore()
    }()

    /// Where the folder settings are kept (ADR 0057, ADR 0072): as the settings are, apart
    /// from the real ones for UI tests, screenshots and the sandbox, so none of them reads,
    /// changes or clears the user's. A UI test's folder is beside its root and named after
    /// it, so a test that starts the app again finds what it saved, and the test, whose own
    /// temporary folder is not the app's, can put settings there first.
    static var folderSettingsDirectory: URL {
        let temporary = FileManager.default.temporaryDirectory
        if let root {
            return root.deletingLastPathComponent().appendingPathComponent(
                root.lastPathComponent + folderSettingsSuffix, isDirectory: true)
        }
        if UserDefaults.standard.bool(forKey: freshSettingsArgument) {
            return temporary.appendingPathComponent(
                UUID().uuidString + folderSettingsSuffix, isDirectory: true)
        }
        if !sandboxVolumes.isEmpty {
            return FolderSettingsStore.defaultDirectory.appendingPathComponent(
                sandboxFolderSettings, isDirectory: true)
        }
        return FolderSettingsStore.defaultDirectory
    }

    /// What add-ons found in contents (ADR 0059): in the app's `Caches` folder, or beside the
    /// folder settings for UI tests, screenshots and the sandbox, so none of them reads the
    /// user's or leaves what it found for the next run.
    static var contentValues: ContentValuesCache? {
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""
        guard folderSettingsDirectory == FolderSettingsStore.defaultDirectory else {
            return ContentValuesCache(
                file: folderSettingsDirectory.appendingPathComponent("ContentValues.plist"),
                generation: "\(build)-\(ContentValuesCache.extractionVersion)")
        }
        return ContentValuesCache.inCaches(build: build)
    }

    /// Where folder structure templates are kept (ADR 0091): beside the folder settings, so
    /// UI tests, screenshots and the sandbox never read or change the user's templates.
    static var folderTemplatesDirectory: URL {
        folderSettingsDirectory.appendingPathComponent("Templates", isDirectory: true)
    }

    /// Where a file to open in another app is noted instead, in a Debug build only.
    static var openedLog: URL? {
        #if DEBUG
            UserDefaults.standard.string(forKey: openedLogArgument).map {
                URL(fileURLWithPath: $0)
            }
        #else
            nil
        #endif
    }

    /// The file a user's command is noted in instead of run, in a Debug build only, for the
    /// UI tests (ADR 0155).
    static var commandLog: URL? {
        #if DEBUG
            UserDefaults.standard.string(forKey: commandLogArgument).map {
                URL(fileURLWithPath: $0)
            }
        #else
            nil
        #endif
    }

    /// Adds the command given with `-TreewiseSyncedCommand` to `settings` as sync would, in
    /// a Debug build only, so UI tests can try what a command from outside this Mac asks.
    @MainActor static func takeOverSyncedCommand(in settings: BrowserSettings) {
        #if DEBUG
            guard let given = UserDefaults.standard.string(forKey: syncedCommandArgument),
                let divider = given.range(of: ": ")
            else { return }
            var commands = settings.customCommands
            _ = commands.add(
                name: String(given[..<divider.lowerBound]),
                command: String(given[divider.upperBound...]))
            settings.takeOver(commands)
        #endif
    }

    /// The trial's start given at launch, in a Debug build only, to try a trial's days.
    static var trialStart: Date? {
        #if DEBUG
            UserDefaults.standard.string(forKey: trialStartArgument).flatMap {
                try? Date($0, strategy: .iso8601.year().month().day())
            }
        #else
            nil
        #endif
    }

    /// The app's licences, kept as above (ADR 0071).
    @MainActor static func licenceKeeper(for settings: BrowserSettings) -> LicenceKeeper {
        LicenceKeeper(settings: settings, secure: secureStore, trialStart: trialStart)
    }
}
