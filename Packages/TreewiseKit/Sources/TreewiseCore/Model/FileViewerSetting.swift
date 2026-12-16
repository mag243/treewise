/// The Mac's setting that names the app which shows files in Finder's place, for every app
/// of the user (ADR 0177): the system's own on a Mac, memory in tests and test runs.
public protocol FileViewerSetting: AnyObject {
    /// The bundle identifier the setting names, or nil when it is not set.
    var named: String? { get }
    /// Names `bundleIdentifier`; nil removes the setting. False when it could not be written.
    func name(_ bundleIdentifier: String?) -> Bool
}
