import AppKit
import TreewiseCore
import TreewiseFileSystem
import TreewiseUI

/// Go to Folder… (ADR 0205): the field over this window, whose folder opens here or in a tab
/// beside it.
extension BrowserWindowController {
    @objc func goToFolder(_ sender: Any?) {
        guard let window, window.attachedSheet == nil else { return }
        let (browser, pane) = (browser, browser.layout.focusedPaneIndex)
        let panel = GoToFolderPanel(model: goToFolderModel()) { [weak window] folder, inTab in
            if inTab {
                AppServices.windows.openTab(at: folder, beside: window)
            } else {
                window?.makeKeyAndOrderFront(nil)
                Task { await browser.navigate(pane: pane, to: folder) }
            }
        }
        panel.show(over: window)
    }

    private func goToFolderModel() -> GoToFolderModel {
        let browser = browser
        let boundary = (LaunchOptions.boundary ?? []).map {
            MountPoint(path: $0.path, name: $0.lastPathComponent)
        }
        let shown = browser.layout.focusedPane.activeTab.folder
        let home = LaunchOptions.homeFolder.path
        return GoToFolderModel(
            recent: browser.settings.recentFolders.folders, shown: shown,
            finder: AppServices.folderFinder,
            names: { folder in
                browser.addressPath(of: folder, boundary: boundary)
                    .filter { $0.path != FileItem.ID.computer.rawValue }.map(\.name)
            },
            resolve: { text in
                TypedPath.resolve(text, home: home, current: home).map { FileItem.ID($0) }
            },
            isFolder: { [fileSystem = browser.fileSystem] in
                (try? await fileSystem.item(at: $0))?.isContainer == true
            })
    }
}
