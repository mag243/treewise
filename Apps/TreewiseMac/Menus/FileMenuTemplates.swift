import AppKit
import Observation
import TreewiseCore
import TreewiseUI

/// The template items of the File menu, below New Folder (ADR 0091, ADR 0099): New Folders
/// from Template ▸ and Paste Folder Structure… for the folder shown, Add Missing Folders
/// from… for a year's own folder, and Save Folder Structure as Template… and Copy Folder
/// Structure for a single folder selected.
///
/// Invariant: the items stay in the menu for the app's life, in the same places, changed in
/// place and greyed where they do not apply; Add Missing Folders from…, whose title names a
/// year's folder, is hidden outside one. They follow the window in front as it changes,
/// not as the menu is read: a reader counts no hidden item, so one that showed itself during
/// a read would move every item below it under a reader that reads the menu in parts, as
/// VoiceOver or a UI test.
@MainActor
final class FileMenuTemplates: NSObject, NSMenuDelegate, NSMenuItemValidation {
    /// The File menu's delegate, kept for the app's life.
    static let shared = FileMenuTemplates()

    /// What New Folders from Template ▸ lists, and where its items make folders.
    private struct Listed: Equatable {
        let browser: ObjectIdentifier
        let folder: FileItem.ID
        let templates: [String]
    }

    private let newFolders = NSMenuItem(
        title: String(localized: "New Folders from Template"), action: nil, keyEquivalent: "")
    private let missing = NSMenuItem(title: "", action: #selector(run(_:)), keyEquivalent: "")
    private let save = NSMenuItem(
        title: String(localized: "Save Folder Structure as Template…"),
        action: #selector(run(_:)), keyEquivalent: "")
    private let copy = NSMenuItem(
        title: String(localized: "Copy Folder Structure"), action: #selector(run(_:)),
        keyEquivalent: "")
    private let paste = NSMenuItem(
        title: String(localized: "Paste Folder Structure…"), action: #selector(run(_:)),
        keyEquivalent: "")
    private var listed: Listed?
    /// Counts the times the items began to follow a window; a change heard for an earlier
    /// count is of a window that is in front no more.
    private var following = 0

    /// The template items, in the menu's order.
    var items: [NSMenuItem] { [newFolders, missing, save, copy, paste] }

    override private init() {
        super.init()
        let submenu = NSMenu(title: newFolders.title)
        submenu.autoenablesItems = false
        newFolders.submenu = submenu
        newFolders.isEnabled = false
        for item in [missing, save, copy, paste] { item.target = self }
        missing.isHidden = true
        for (item, symbol) in [
            (save, FolderTemplateMenu.saveSymbol), (copy, FolderTemplateMenu.copySymbol),
        ] {
            item.show(NSImage(systemSymbolName: symbol, accessibilityDescription: nil))
        }
        NotificationCenter.default.addObserver(
            self, selector: #selector(windowCameToFront(_:)),
            name: NSWindow.didBecomeKeyNotification, object: nil)
    }

    /// Covers what the items follow without hearing of it, as the pasteboard.
    func menuNeedsUpdate(_ menu: NSMenu) {
        update()
    }

    @objc private func windowCameToFront(_ notification: Notification) {
        follow()
    }

    /// Brings the items up to date and again after the next change in what they show: the
    /// selection, the folder, the saved templates.
    private func follow() {
        following += 1
        let count = following
        withObservationTracking {
            update()
        } onChange: { [weak self] in
            Task { @MainActor in
                guard let self, count == self.following else { return }
                self.follow()
            }
        }
    }

    /// Makes the items those of the window in front as it is now.
    private func update() {
        showTemplates()
        for item in [missing, save, copy, paste] {
            let made = made(for: item)
            // The others stay, greyed, where they do not apply.
            item.isHidden = made == nil && item === missing
            guard let made else { continue }
            if item.title != made.title { item.title = made.title }
            if item.image == nil { item.show(made.image) }
        }
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        made(for: menuItem)?.isEnabled ?? false
    }

    /// The browser of the window in front, or nil when that is no browser window.
    private var browser: BrowserState? {
        (NSApp.keyWindow?.windowController as? BrowserWindowController)?.browser
    }

    /// The item `slot` stands for, made for the window in front as it is now; nil where it
    /// does not apply.
    private func made(for slot: NSMenuItem) -> NSMenuItem? {
        guard let browser else { return nil }
        let folder = browser.layout.focusedPane.activeTab.folder
        let selected = browser.selectedItems
        let one = selected.count == 1 ? selected[0] : nil
        if slot === missing {
            return FolderTemplateMenu.missingItem(
                for: folder, browser: browser, undoManager: SharedUndo.manager,
                enabled: browser.canAddItems)
        }
        if slot === save {
            return one.flatMap { FolderTemplateMenu.saveItem(for: $0, browser: browser) }
        }
        if slot === copy {
            return one.flatMap { FolderTemplateMenu.copyItem(for: $0, browser: browser) }
        }
        if slot === paste {
            return FolderTemplateMenu.pasteItem(
                in: folder, browser: browser, undoManager: SharedUndo.manager,
                enabled: browser.canAddItems)
        }
        return nil
    }

    /// Lists the saved templates under New Folders from Template ▸, anew only when the list,
    /// the folder or the window changed.
    private func showTemplates() {
        guard let browser else {
            newFolders.isEnabled = false
            return
        }
        newFolders.isEnabled = browser.canAddItems
        let folder = browser.layout.focusedPane.activeTab.folder
        let now = Listed(
            browser: ObjectIdentifier(browser), folder: folder,
            templates: FolderTemplatesService.templates.templates.map { "\($0.id) \($0.name)" })
        guard now != listed,
            let made = FolderTemplateMenu.newFoldersItem(
                in: folder, browser: browser, undoManager: SharedUndo.manager),
            let fresh = made.submenu
        else { return }
        listed = now
        if newFolders.image == nil { newFolders.image = made.image }
        let entries = fresh.items
        fresh.removeAllItems()
        newFolders.submenu?.items = entries
    }

    /// Runs what `sender` stands for.
    @objc private func run(_ sender: NSMenuItem) {
        guard let made = made(for: sender), made.isEnabled, let action = made.action else { return }
        NSApp.sendAction(action, to: made.target, from: made)
    }
}
