import AppKit
import TreewiseCore
import TreewiseUI

/// Go to Folder… (ADR 0205): the field over this window, whose folder opens here or in a tab
/// beside it.
extension BrowserWindowController {
    @objc func goToFolder(_ sender: Any?) {
        guard let window, window.attachedSheet == nil else { return }
        let (browser, pane) = (browser, browser.layout.focusedPaneIndex)
        let model = GoToFolderModel.forApp(
            locations: browser.locations, shown: browser.layout.focusedPane.activeTab.folder)
        let panel = GoToFolderPanel(model: model) { [weak window] folder, inTab in
            if inTab {
                AppServices.windows.openTab(at: folder, beside: window)
            } else {
                window?.makeKeyAndOrderFront(nil)
                Task { await browser.navigate(pane: pane, to: folder) }
            }
        }
        panel.show(over: window)
    }
}
