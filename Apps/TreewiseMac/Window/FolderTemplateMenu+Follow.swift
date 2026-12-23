import AppKit
import TreewiseCore
import TreewiseUI

/// Follow Template ▸ on a folder (ADR 0199): the templates that fit it first, then the others,
/// the one it follows checked, and Stop Following.
extension FolderTemplateMenu {
    /// The submenu for `folder`; nil without templates.
    static func followItem(for folder: FileItem, browser: BrowserState) -> NSMenuItem? {
        let templates = FolderTemplatesService.templates.templates
        guard folder.kind == .folder, !templates.isEmpty else { return nil }
        let item = NSMenuItem(
            title: String(localized: "Follow Template"), action: nil, keyEquivalent: "")
        item.image = NSImage(systemSymbolName: "link", accessibilityDescription: nil)
        let submenu = NSMenu()
        submenu.autoenablesItems = false
        for template in templates {
            submenu.addItem(self.item(template, followed: nil, folder: folder, browser: browser))
        }
        item.submenu = submenu
        // The folder is read away from the menu, which opens at once and is put in order
        // when that is done.
        Task { [weak submenu] in
            let tree = try? await browser.fileSystem.folderTree(of: folder)
            let followed = await FolderTemplatesService.bar(for: browser).templates(
                madeFrom: folder.id
            ).first
            guard let submenu else { return }
            fill(submenu, templates, tree: tree, followed: followed) {
                self.item($0, followed: followed, folder: folder, browser: browser)
            }
            if let followed {
                submenu.addItem(.separator())
                submenu.addItem(stopItem(followed, folder: folder.id, browser: browser))
            }
        }
        return item
    }

    private static func fill(
        _ menu: NSMenu, _ templates: [FolderTemplate], tree: FolderTree?,
        followed: FolderTemplate?, item: (FolderTemplate) -> NSMenuItem
    ) {
        menu.removeAllItems()
        let fitting = templates.filter { template in tree.map(template.fits) ?? false }
        let others = templates.filter { template in !fitting.contains { $0.id == template.id } }
        if !fitting.isEmpty {
            menu.addItem(.sectionHeader(title: String(localized: "Fits This Folder")))
            for template in fitting { menu.addItem(item(template)) }
            if !others.isEmpty {
                menu.addItem(.sectionHeader(title: String(localized: "Other Templates")))
            }
        }
        for template in others { menu.addItem(item(template)) }
    }

    private static func item(
        _ template: FolderTemplate, followed: FolderTemplate?, folder: FileItem,
        browser: BrowserState
    ) -> NSMenuItem {
        let item = ClosureMenuItem(template.name + "…", symbol: "folder") {
            guard let window = NSApp.keyWindow else { return }
            Task {
                await FollowTemplateSheet.present(
                    template, for: folder, browser: browser, on: window)
            }
        }
        item.state = template.id == followed?.id ? .on : .off
        return item
    }

    private static func stopItem(
        _ template: FolderTemplate, folder: FileItem.ID, browser: BrowserState
    ) -> NSMenuItem {
        ClosureMenuItem(
            String(localized: "Stop Following “\(template.name)”"), symbol: "xmark.circle"
        ) {
            Task { await FolderTemplatesService.stop(folder, following: template, in: browser) }
        }
    }
}
