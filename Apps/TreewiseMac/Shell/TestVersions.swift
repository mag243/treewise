import AppKit
import TreewiseCore
import TreewiseFileSystem
import TreewiseUI
import os

/// Test versions (ADR 0201): whether this Mac receives them, which one this is, and the
/// copies of the settings made before one runs.
@MainActor
enum TestVersions {
    private static let logger = Logger(subsystem: LogSubsystem.name, category: "TestVersions")
    private static let receivesKey = "receivesTestVersions"
    private static let lastVersionKey = "lastVersion"
    private static let syncsKey = "syncsSettings"
    /// The Info.plist's number of the test version, which `publish beta` stamps.
    private static let numberKey = "TreewiseTestVersion"
    /// Sparkle's channel the test versions are in.
    static let channel = "beta"

    private static var store: any SettingsStoring { LaunchOptions.settingsStore }

    /// Whether Check for Updates offers test versions too.
    static var receives: Bool {
        get { store.setting(receivesKey) == "true" }
        set { store.setSetting(String(newValue), for: receivesKey) }
    }

    /// This version as About says it: `1.7.0`, or `1.7.0 beta 2` for a test version.
    static var version: String {
        let version = info("CFBundleShortVersionString") ?? ""
        return info(numberKey).map { "\(version) \(channel) \($0)" } ?? version
    }

    /// The copies of the settings, beside Treewise's own folder.
    static let backups: SettingsBackups = {
        let settings = LaunchOptions.folderSettingsDirectory
        return SettingsBackups(
            of: settings,
            in: settings.deletingLastPathComponent().appendingPathComponent(
                settings.lastPathComponent + " Backups", isDirectory: true))
    }()

    /// Before anything reads the settings: puts a copy back when that was asked for and
    /// broken off, and copies the settings when this test version runs for the first time.
    static func prepareAtLaunch() {
        guard LaunchOptions.isUnconfinedRelease else { return }
        restoreIfAsked()
        let last = store.setting(lastVersionKey)
        guard last != version else { return }
        if info(numberKey) != nil { copySettings(madeBy: last ?? "") }
        store.setSetting(version, for: lastVersionKey)
    }

    /// Copies the settings now, made by `version`; whether that went well.
    @discardableResult
    static func copySettings(madeBy version: String = version) -> Bool {
        do {
            try backups.make(version: version, preferences: preferences, now: .now)
            return true
        } catch {
            logger.error("The settings were not copied: \(error.localizedDescription)")
            return false
        }
    }

    /// Puts back the copy asked for, as Treewise quits. Sync goes off with it, as the cloud
    /// drives would bring the newer settings back at once.
    static func restoreIfAsked() {
        do {
            guard
                var restored = try backups.restoreIfAsked(
                    version: version, preferences: preferences, now: .now)
            else { return }
            restored[syncsKey] = "false"
            guard keepsPreferences, let domain = Bundle.main.bundleIdentifier else { return }
            UserDefaults.standard.setPersistentDomain(restored, forName: domain)
        } catch {
            logger.error("The settings were not put back: \(error.localizedDescription)")
        }
    }

    /// Only a run with the user's own settings touches the user's preferences.
    private static var keepsPreferences: Bool { store === UserDefaults.standard }

    private static var preferences: [String: Any] {
        guard keepsPreferences, let domain = Bundle.main.bundleIdentifier else { return [:] }
        return UserDefaults.standard.persistentDomain(forName: domain) ?? [:]
    }

    private static func info(_ key: String) -> String? {
        Bundle.main.object(forInfoDictionaryKey: key) as? String
    }
}
