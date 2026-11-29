import Foundation
import TreewiseUI

/// Asks the user's shell which programs of the user's commands it finds (ADR 0155): when
/// Treewise starts, when a command changes or arrives through sync, and when Treewise becomes
/// active again, so a tool just installed in the Terminal is offered on the way back. Not
/// while commands cannot run, as while confined, when no shell is started.
@MainActor
enum CommandChecks {
    /// Follows the commands from now on.
    static func start() {
        guard TerminalOpener.commandsAvailable, LaunchOptions.commandLog == nil else { return }
        Observing.follow(AppServices.settings) { settings in
            let commands = settings.customCommands
            Task { await AppServices.commandAvailability.check(commands) }
        }
    }

    /// Asks again, as when Treewise becomes active.
    static func checkAgain() {
        guard TerminalOpener.commandsAvailable, LaunchOptions.commandLog == nil else { return }
        let commands = AppServices.settings.customCommands
        Task { await AppServices.commandAvailability.check(commands) }
    }
}
