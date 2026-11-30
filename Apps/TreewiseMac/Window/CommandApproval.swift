import AppKit
import TreewiseCore
import TreewiseUI

/// Asks before a command whose text came from outside this Mac runs (ADR 0155): Run, Cancel,
/// and Restore Previous for a changed one or Remove Command… for a new one, which asks once
/// more, as it removes the command on every Mac. Running marks the text seen; Cancel asks
/// again the next time.
@MainActor
enum CommandApproval {
    /// Runs `run` at once when `command` was seen on this Mac, else when the user chooses Run.
    static func ask(
        for command: CustomCommand, settings: BrowserSettings, run: @escaping () -> Void
    ) {
        let standing = settings.standing(of: command)
        guard standing != .approved else { return run() }
        let alert = makeAlert(for: command, standing: standing)
        let answered: (NSApplication.ModalResponse) -> Void = { response in
            switch response {
            case .alertFirstButtonReturn:
                settings.approve(command)
                run()
            case .alertThirdButtonReturn where standing == .new:
                // After this sheet has gone, as a window takes one sheet at a time.
                DispatchQueue.main.async { confirmRemoving(command, settings: settings) }
            case .alertThirdButtonReturn:
                settle(command, standing: standing, settings: settings)
            default:
                break
            }
        }
        show(alert, answered: answered)
    }

    /// Asks whether to remove `command` from every Mac, Cancel being the default.
    private static func confirmRemoving(_ command: CustomCommand, settings: BrowserSettings) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = String(localized: "Remove “\(command.name)” from All Your Macs?")
        alert.informativeText = String(
            localized: "It is removed here and, through sync, on your other Macs.")
        let remove = alert.addButton(withTitle: String(localized: "Remove"))
        remove.hasDestructiveAction = true
        remove.keyEquivalent = ""
        let cancel = alert.addButton(withTitle: String(localized: "Cancel"))
        cancel.keyEquivalent = "\r"
        show(alert) { response in
            if response == .alertFirstButtonReturn { settings.customCommands.remove(command.id) }
        }
    }

    /// Shows `alert` on the key window as a sheet, else on its own.
    private static func show(
        _ alert: NSAlert, answered: @escaping (NSApplication.ModalResponse) -> Void
    ) {
        if let window = NSApp.keyWindow {
            alert.beginSheetModal(for: window, completionHandler: answered)
        } else {
            answered(alert.runModal())
        }
    }

    /// Restore Previous, or Remove Command for a command this Mac never saw, at once, as in
    /// Settings.
    static func settle(
        _ command: CustomCommand, standing: ApprovedCommands.Standing, settings: BrowserSettings
    ) {
        switch standing {
        case .changed: settings.restorePrevious(command)
        case .new: settings.customCommands.remove(command.id)
        case .approved: break
        }
    }

    private static func makeAlert(
        for command: CustomCommand, standing: ApprovedCommands.Standing
    ) -> NSAlert {
        let alert = NSAlert()
        alert.alertStyle = .warning
        var text = String(
            localized: "It came through sync. Run it only if you recognize it:\n\(command.command)")
        if case .changed(let previous) = standing {
            alert.messageText = String(localized: "“\(command.name)” Was Changed Outside This Mac")
            text += "\n\n" + String(localized: "This Mac knew:\n\(previous)")
        } else {
            alert.messageText = String(localized: "“\(command.name)” Was Added Outside This Mac")
        }
        alert.informativeText = text
        alert.addButton(withTitle: String(localized: "Run"))
        alert.addButton(withTitle: String(localized: "Cancel"))
        alert.addButton(
            withTitle: standing == .new
                ? String(localized: "Remove Command…") : String(localized: "Restore Previous"))
        return alert
    }
}
