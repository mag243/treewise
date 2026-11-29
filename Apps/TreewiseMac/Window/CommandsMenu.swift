import AppKit
import TreewiseCore
import TreewiseUI

/// Commands ▸, after Open in Terminal in the context menus and the File menu (ADR 0155): the
/// user's commands that apply to what was clicked, in the order of Settings, the default on
/// ⌥⌃⌘T, and Edit Commands… last.
@MainActor
enum CommandsMenu {
    /// ⌥⌃⌘T, a variant of Open in Terminal's ⌃⌘T (ADR 0142).
    static let defaultKey = "t"
    static let defaultModifiers: NSEvent.ModifierFlags = [.command, .control, .option]

    /// Commands ▸ for `items`, or the folder shown with none; nil where commands cannot run,
    /// as while confined.
    static func item(for items: [FileItem], browser: BrowserState) -> NSMenuItem? {
        guard TerminalOpener.commandsAvailable else { return nil }
        let item = NSMenuItem(title: String(localized: "Commands"), action: nil, keyEquivalent: "")
        let menu = NSMenu(title: item.title)
        menu.autoenablesItems = false
        menu.items = entries(for: items, browser: browser)
        item.submenu = menu
        return item
    }

    /// The submenu's items: the commands that apply, or a line saying why there are none,
    /// then Edit Commands….
    static func entries(for items: [FileItem], browser: BrowserState?) -> [NSMenuItem] {
        // Confined (ADR 0019), only the way to Settings.
        var entries = TerminalOpener.commandsAvailable ? commands(for: items, browser: browser) : []
        if !entries.isEmpty { entries.append(.separator()) }
        entries.append(
            ClosureMenuItem(String(localized: "Edit Commands…")) { SettingsWindow.showCommands() })
        return entries
    }

    private static func commands(for items: [FileItem], browser: BrowserState?) -> [NSMenuItem] {
        let settings = AppServices.settings
        if let terminal = TerminalOpener.terminalWithoutCommands(in: settings) {
            return [note(String(localized: "\(terminal) Can't Run Commands"))]
        }
        guard !settings.customCommands.commands.isEmpty else { return [] }
        let offered =
            browser?.offeredCommands(
                for: items, missing: AppServices.commandAvailability.missing, on: .today) ?? []
        guard !offered.isEmpty else { return [note(String(localized: "No Commands Here"))] }
        return offered.map { run($0, settings: settings) }
    }

    private static func run(_ offered: OfferedCommand, settings: BrowserSettings) -> NSMenuItem {
        let item = ClosureMenuItem(offered.command.name) {
            TerminalOpener.run(offered, settings: settings)
        }
        item.toolTip = offered.line
        if offered.isDefault {
            item.keyEquivalent = defaultKey
            item.keyEquivalentModifierMask = defaultModifiers
        }
        return item
    }

    private static func note(_ text: String) -> NSMenuItem {
        let item = NSMenuItem(title: text, action: nil, keyEquivalent: "")
        item.isEnabled = false
        return item
    }
}

extension FolderTemplateValues.Day {
    /// Today in the user's calendar, for a command's `{date}` and `{year}`.
    static var today: Self {
        let parts = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        return Self(year: parts.year ?? 0, month: parts.month ?? 1, day: parts.day ?? 1)
    }
}
