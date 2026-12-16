import TreewiseCore

/// A file viewer setting kept with a run's own settings instead of the Mac's, for tests
/// and for runs that must not change the Mac they run on (ADR 0177). It lives as long as
/// those settings do, so the user's choice and the setting it follows are never apart.
public final class StandInFileViewerSetting: FileViewerSetting {
    private static let key = "standInFileViewer"

    private let store: any SettingsStoring
    /// Whether writing fails, as where the system refuses it.
    public var refusesWrites = false

    /// Creates a setting kept in `store`.
    public init(store: any SettingsStoring) {
        self.store = store
    }

    public var named: String? { store.setting(Self.key) }

    public func name(_ bundleIdentifier: String?) -> Bool {
        guard !refusesWrites else { return false }
        store.setSetting(bundleIdentifier, for: Self.key)
        return true
    }
}
