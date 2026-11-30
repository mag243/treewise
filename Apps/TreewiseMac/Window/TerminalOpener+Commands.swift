import AppKit
import TreewiseFileSystem
import TreewiseUI

/// Runs a user's command in the chosen terminal (ADR 0155): Treewise writes a small script
/// and opens it with the terminal, which needs no Automation permission.
extension TerminalOpener {
    /// The terminals known to run a script they are given to open. Ghostty, kitty and
    /// Alacritty take a command as their own arguments, and Warp takes none; until those
    /// are tried on a real install (plan M15), only these run commands.
    private static let runsScripts: Set<String> = [defaultApp, "com.googlecode.iterm2"]

    /// Whether commands may run: not while confined (ADR 0019), unless a UI test notes them.
    static var commandsAvailable: Bool { isAvailable || LaunchOptions.commandLog != nil }

    /// The chosen terminal's name when it cannot run a command, else nil.
    static func terminalWithoutCommands(in settings: BrowserSettings) -> String? {
        guard LaunchOptions.commandLog == nil else { return nil }
        let chosen = chosenApp(in: settings)
        guard !runsScripts.contains(chosen) else { return nil }
        return installedApps.first { $0.id == chosen }?.name
    }

    /// Runs `offered` in a new window of the chosen terminal, asking first when its text came
    /// from outside this Mac; a failure shows an alert. Under a UI test it is noted in the
    /// test's log instead.
    static func run(_ offered: OfferedCommand, settings: BrowserSettings) {
        guard commandsAvailable, terminalWithoutCommands(in: settings) == nil else { return }
        CommandApproval.ask(for: offered.command, settings: settings) {
            perform(offered, settings: settings)
        }
    }

    private static func perform(_ offered: OfferedCommand, settings: BrowserSettings) {
        if let log = LaunchOptions.commandLog {
            note(offered, in: log)
            return
        }
        guard
            let app = NSWorkspace.shared.urlForApplication(
                withBundleIdentifier: chosenApp(in: settings))
        else { return }
        Task {
            do {
                let script = try CommandScripts().write(offered.line, in: offered.folder)
                _ = try await NSWorkspace.shared.open(
                    [script], withApplicationAt: app,
                    configuration: NSWorkspace.OpenConfiguration())
            } catch {
                showFailure(error)
            }
        }
    }

    /// Notes the folder and the command on a line of `log`, divided by a tab.
    private static func note(_ offered: OfferedCommand, in log: URL) {
        let line = Data((offered.folder + "\t" + offered.line + "\n").utf8)
        if let handle = try? FileHandle(forWritingTo: log) {
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: line)
            try? handle.close()
        } else {
            try? line.write(to: log)
        }
    }
}
