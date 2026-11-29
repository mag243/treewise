import AppKit

/// Fills File › Commands ▸ as it opens, and as a key is looked for in it, so ⌥⌃⌘T finds the
/// default command for the key window's selection (ADR 0155). The menu is built once, so
/// its delegate makes its items each time.
@MainActor
final class FileMenuCommands: NSObject, NSMenuDelegate {
    /// The submenu's delegate, kept for the app's life.
    static let shared = FileMenuCommands()

    /// Commands ▸, for the File menu.
    static func item() -> NSMenuItem {
        let item = NSMenuItem(title: String(localized: "Commands"), action: nil, keyEquivalent: "")
        let menu = NSMenu(title: item.title)
        menu.delegate = shared
        // Its items say themselves whether they can run.
        menu.autoenablesItems = false
        item.submenu = menu
        return item
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        let browser = (NSApp.keyWindow?.windowController as? BrowserWindowController)?.browser
        menu.items = CommandsMenu.entries(for: browser?.selectedItems ?? [], browser: browser)
    }
}
