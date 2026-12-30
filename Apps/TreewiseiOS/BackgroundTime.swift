import UIKit

/// The time iOS gives an app that leaves the front to end what it is doing, about half a
/// minute. What has not ended by then stands still, and goes on when the app is back.
@MainActor
enum BackgroundTime {
    /// Does `work` in that time, which is handed back as soon as the work has ended.
    static func use(for name: String, _ work: @escaping @MainActor () async -> Void) {
        let application = UIApplication.shared
        var time = UIBackgroundTaskIdentifier.invalid
        let end: @MainActor @Sendable () -> Void = {
            guard time != .invalid else { return }
            application.endBackgroundTask(time)
            time = .invalid
        }
        time = application.beginBackgroundTask(withName: name, expirationHandler: end)
        Task {
            await work()
            end()
        }
    }
}
