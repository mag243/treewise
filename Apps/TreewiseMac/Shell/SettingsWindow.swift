import AppKit

/// The Settings window (⌘,), as Mac apps have it (ADR 0081): a tab view in the
/// window's toolbar with General, Other Apps (ADR 0177), Names (ADR 0057), Templates
/// (ADR 0091, ADR 0099), Commands (ADR 0155) and Add-ons (ADR 0070),
/// laid out as Mac apps lay out settings. It opens on General each time, and
/// changes apply at once.
@MainActor
enum SettingsWindow {
    /// The width of every pane, wide enough for long add-on names and patterns, and the
    /// height of a tab whose list fills it; any other tab is as high as what it holds
    /// (ADR 0023).
    static let paneSize = CGSize(width: 600, height: 600)
    /// The window's identifier, for the UI tests.
    static let identifier = NSUserInterfaceItemIdentifier("TreewiseSettings")

    private static var controller: NSWindowController?
    /// Where Commands is among the tabs.
    private static let commandsTab = 4

    /// Shows the window, made the first time.
    static func show() {
        let controller = controller ?? make()
        self.controller = controller
        (controller.contentViewController as? NSTabViewController)?.selectedTabViewItemIndex = 0
        controller.window?.center()
        controller.showWindow(nil)
        // Settings shows synced settings: the newest, even if a change was not heard.
        Task { await SyncWatcher.refresh() }
    }

    /// Shows the window at Commands, as Edit Commands… does (ADR 0155).
    static func showCommands() {
        show()
        let tabs = controller?.contentViewController as? NSTabViewController
        tabs?.selectedTabViewItemIndex = commandsTab
    }

    private static func make() -> NSWindowController {
        let settings = AppServices.settings
        let tabs = NSTabViewController()
        tabs.tabStyle = .toolbar
        tabs.addTabViewItem(
            pane(
                SettingsGeneralPane(
                    settings: settings, updater: AppServices.updater, sync: AppServices.sync),
                "General", "gearshape"))
        tabs.addTabViewItem(
            pane(
                SettingsOtherAppsPane(
                    settings: settings, fileViewer: AppServices.fileViewer,
                    git: AppServices.gitStatus),
                "Other Apps", "arrow.up.forward.app"))
        let names = SettingsNamesPane(settings: settings)
        // Made now, so it reads which add-ons are on and knows its height before it shows.
        _ = names.view
        tabs.addTabViewItem(pane(names, "Names", "textformat"))
        tabs.addTabViewItem(
            pane(
                TemplatesSettingsTab(model: FolderTemplatesService.templates), "Templates",
                "folder.badge.gearshape"))
        tabs.addTabViewItem(
            pane(CommandsSettingsTab(settings: settings), "Commands", "apple.terminal"))
        tabs.addTabViewItem(
            pane(
                AddOnsSettingsTab(
                    settings: settings, licences: LaunchOptions.licenceKeeper(for: settings)),
                "Add-ons", "puzzlepiece.extension"))
        let window = NSWindow(contentViewController: tabs)
        window.identifier = identifier
        window.styleMask = [.titled, .closable]
        window.isRestorable = false
        window.tabbingMode = .disallowed
        return NSWindowController(window: window)
    }

    private static func pane(
        _ controller: NSViewController, _ label: String.LocalizationValue, _ symbol: String
    ) -> NSTabViewItem {
        // The tab view controller titles the window by the chosen tab's controller, not
        // by its label, so the controller carries the label too.
        controller.title = String(localized: label)
        let item = NSTabViewItem(viewController: controller)
        item.label = String(localized: label)
        item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: item.label)
        return item
    }
}
