import AppKit
import OSLog
import TreewiseCore
import TreewiseUI

/// Asks at launch whether Treewise shows files instead of Finder again, when the user
/// chose that and the Mac's setting names another app or none, as after a macOS update
/// (ADR 0177). Treewise does not guess who changed it, and never takes the role back from
/// another app unasked.
@MainActor
enum FileViewerQuestion {
    private static let logger = Logger(subsystem: LogSubsystem.name, category: "fileviewer")

    /// Checks the Mac's setting and asks when it needs an answer.
    static func askIfNeeded() {
        let model = AppServices.fileViewer
        switch model.checkAtLaunch() {
        case .nothing: return
        case .failed: showFailure()
        case .ask(let other): ask(model, other: other)
        }
    }

    private static func ask(_ model: FileViewerModel, other: String?) {
        logger.info("The file viewer setting names \(other ?? "no app", privacy: .public)")
        let alert = NSAlert()
        alert.messageText = String(localized: "Treewise no longer shows files instead of Finder")
        if let other {
            alert.informativeText = String(
                localized: "\(appName(other)) is now set to show files instead of Finder.")
        } else {
            alert.informativeText = String(
                localized:
                    "The setting was turned off outside Treewise, for example by a macOS update."
            )
            alert.showsSuppressionButton = true
            alert.suppressionButton?.title = String(
                localized: "Turn on again automatically from now on")
        }
        alert.addButton(withTitle: String(localized: "Turn On Again"))
        alert.addButton(withTitle: String(localized: "Leave Off"))
        let turnsOn = alert.runModal() == .alertFirstButtonReturn
        let unasked = alert.suppressionButton?.state == .on
        if !model.answer(turnOnAgain: turnsOn, unaskedFromNowOn: unasked) { showFailure() }
    }

    /// Says that the Mac did not keep the setting; the switch is off by then.
    static func showFailure() {
        let alert = NSAlert()
        alert.messageText = String(localized: "Treewise couldn't be set to show files")
        alert.informativeText = String(
            localized: "macOS didn't keep the setting, so Finder goes on showing files.")
        alert.runModal()
    }

    /// The name of the app with `bundleIdentifier` as Finder shows it, or the identifier
    /// itself for an app that is not on this Mac.
    private static func appName(_ bundleIdentifier: String) -> String {
        guard
            let url = NSWorkspace.shared.urlForApplication(
                withBundleIdentifier: bundleIdentifier)
        else { return bundleIdentifier }
        return FileManager.default.displayName(atPath: url.path)
    }
}
