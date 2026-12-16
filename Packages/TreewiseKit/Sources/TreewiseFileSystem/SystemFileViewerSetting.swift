import Foundation
import TreewiseCore

/// macOS's own setting for the app that shows files in Finder's place: `NSFileViewer`, kept
/// for every app of the user (ADR 0177). An app that is not sandboxed can write it.
public final class SystemFileViewerSetting: FileViewerSetting {
    private static var key: CFString { "NSFileViewer" as CFString }

    /// Creates the setting.
    public init() {}

    public var named: String? {
        CFPreferencesCopyValue(
            Self.key, kCFPreferencesAnyApplication, kCFPreferencesCurrentUser,
            kCFPreferencesAnyHost) as? String
    }

    public func name(_ bundleIdentifier: String?) -> Bool {
        CFPreferencesSetValue(
            Self.key, bundleIdentifier as CFString?, kCFPreferencesAnyApplication,
            kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        let kept = CFPreferencesSynchronize(
            kCFPreferencesAnyApplication, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        return kept && named == bundleIdentifier
    }
}
