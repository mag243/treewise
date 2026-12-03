import Foundation
import TreewiseCore
import TreewiseFileSystem
import TreewiseUI

/// Loads the model that reads a logo's text in the background, once, when an add-on that
/// reads logos is on (ADR 0163): when Treewise starts, when the add-ons are turned on or
/// off, and when the overview opens. Not in a run for UI tests, which would wait for it
/// behind every launch.
@MainActor
enum RecognitionWarming {
    private static let warmUp = RecognitionWarmUp {
        // Loading blocks for seconds at most once; a utility queue keeps it off the
        // main actor and the cooperative pool.
        DispatchQueue.global(qos: .utility).async { ContentExtractor().warmRecognition() }
    }

    /// Follows the add-ons from now on.
    static func start() {
        guard !LaunchOptions.isTestRun else { return }
        Observing.follow(AppServices.settings) { settings in
            warm(preferences: settings.addOns, settings: settings)
        }
    }

    /// Warms when it is due, as when the overview opens.
    static func warmIfDue() {
        guard !LaunchOptions.isTestRun else { return }
        warm(preferences: AppServices.settings.addOns, settings: AppServices.settings)
    }

    private static func warm(preferences: AddOnPreferences, settings: BrowserSettings) {
        let licence = LaunchOptions.licenceKeeper(for: settings).context()
        Task {
            await warmUp.warmIfDue(
                host: AppServices.moduleHost, licence: licence, preferences: preferences)
        }
    }
}
