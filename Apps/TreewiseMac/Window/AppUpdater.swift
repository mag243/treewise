import AppKit
import Sparkle
import TreewiseCore

/// Sparkle's updater (ADR 0032). It starts only in an unconfined Release
/// build (`LaunchOptions.isUnconfinedRelease`), so a development build never
/// offers to replace itself with a release. The target of "Check for
/// Updates…" in the app menu, which it enables when it can check (ADR 0081),
/// and what the toggle in Settings › General changes.
@MainActor
final class AppUpdater: NSObject, NSMenuItemValidation {
    /// Whether Sparkle looks for a new version once a day by itself; it reads and writes
    /// Sparkle's own setting.
    var checksAutomatically: Bool {
        get { isRunning && controller.updater.automaticallyChecksForUpdates }
        set { controller.updater.automaticallyChecksForUpdates = newValue }
    }
    /// Whether the updater started; Settings disables its toggle when not.
    let isRunning: Bool

    private let channels = UpdateChannels()
    private let names = UpdateNames()
    private let controller: SPUStandardUpdaterController

    override init() {
        isRunning = LaunchOptions.isUnconfinedRelease
        controller = SPUStandardUpdaterController(
            startingUpdater: false, updaterDelegate: channels, userDriverDelegate: names)
        super.init()
        guard isRunning else { return }
        controller.startUpdater()
    }

    /// Looks for a new version now and shows what it finds.
    @objc func checkForUpdates(_ sender: Any?) {
        controller.checkForUpdates(sender)
    }

    /// Whether "Check for Updates…" can run now: the updater started and is not busy.
    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        isRunning && controller.updater.canCheckForUpdates
    }
}

/// Which of the appcast's versions Sparkle offers beside the releases: the test versions
/// where this Mac receives them (ADR 0201), asked each time it looks.
private final class UpdateChannels: NSObject, SPUUpdaterDelegate {
    func allowedChannels(for updater: SPUUpdater) -> Set<String> {
        MainActor.assumeIsolated { TestVersions.receives ? [TestVersions.channel] : [] }
    }
}

/// Names the versions in Sparkle's windows as About does, so a test version, the next one
/// and the release can be told apart (ADR 0201).
private final class UpdateNames: NSObject, SPUStandardUserDriverDelegate, SUVersionDisplay {
    func standardUserDriverRequestsVersionDisplayer() -> (any SUVersionDisplay)? { self }

    func formatUpdateVersion(
        fromUpdate update: SUAppcastItem,
        andBundleDisplayVersion bundleVersion: AutoreleasingUnsafeMutablePointer<NSString>,
        withBundleVersion build: String
    ) -> String {
        bundleVersion.pointee = MainActor.assumeIsolated { TestVersions.version } as NSString
        return TestVersionName.text(
            version: update.displayVersionString,
            download: update.fileURL?.absoluteString ?? "")
    }

    func formatBundleDisplayVersion(
        _ version: String, withBundleVersion build: String, matchingUpdate: SUAppcastItem?
    ) -> String {
        MainActor.assumeIsolated { TestVersions.version }
    }
}
