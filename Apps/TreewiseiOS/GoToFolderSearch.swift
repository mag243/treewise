import Foundation
import TreewiseCore
import TreewiseFileSystem
import TreewiseUI

/// One use of Go to Folder (ADR 0213): what its list shows, and the finder that looks
/// through the locations from `run` until `end`.
@MainActor
final class GoToFolderSearch: Identifiable {
    let model: GoToFolderModel
    private let finder: FoldersBelow

    init(browser: BrowserState, reader: LocalFileSystem, text: String = "") {
        let settings = browser.settings
        finder = FoldersBelow(roots: browser.locations, fileSystem: reader)
        model = GoToFolderModel(
            recent: settings.recentFolders.folders.filter(reader.isInsideBoundary),
            favorites: browser.favorites.map(\.id),
            shown: browser.layout.focusedPane.activeTab.folder, finder: finder,
            home: URL.homeDirectory.path,
            names: { PathBar.crumbs(of: $0, in: browser).map(\.name) },
            subfolders: { folder in
                let items = (try? await reader.contents(of: folder)) ?? []
                return items.filter {
                    $0.isContainer && (settings.showsHiddenFiles || !$0.isHidden)
                }
                .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            },
            isFolder: { (try? await reader.item(at: $0))?.isContainer == true })
        model.text = text
    }

    /// Looks through the locations and reads what the list needs.
    func run() async {
        await finder.start()
        await model.prepare()
        await model.leaveOutGone()
    }

    /// Ends the looking, as the field or the sheet closes.
    func end() {
        model.stop()
        Task { [finder] in await finder.stop() }
    }
}
