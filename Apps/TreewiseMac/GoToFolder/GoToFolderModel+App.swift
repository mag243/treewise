import TreewiseCore
import TreewiseFileSystem
import TreewiseUI

extension GoToFolderModel {
    /// Go to Folder's field for this app: its recent folders, Spotlight's others, and names
    /// as the address bar has them, from the sidebar's `locations` on. `shown` is the folder
    /// open now, where a relative path starts.
    static func forApp(locations: [FileItem], shown: FileItem.ID?) -> GoToFolderModel {
        let reader = LocalFileSystem(locations: LaunchOptions.locations)
        return GoToFolderModel(
            recent: AppServices.settings.recentFolders.folders, shown: shown,
            finder: AppServices.folderFinder, home: LaunchOptions.homeFolder.path,
            names: { FolderPath.crumbs(of: $0, locations: locations).map(\.name) },
            subfolders: { folder in
                let showsHidden = AppServices.settings.showsHiddenFiles
                let items = (try? await reader.contents(of: folder)) ?? []
                return items.filter { $0.isContainer && (showsHidden || !$0.isHidden) }
                    .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            },
            isFolder: { (try? await reader.item(at: $0))?.isContainer == true })
    }
}

/// A folder's path as the address bar shows it, without This Mac before it.
@MainActor
enum FolderPath {
    static func crumbs(of folder: FileItem.ID, locations: [FileItem]) -> [PathComponent] {
        let boundary = (LaunchOptions.boundary ?? []).map {
            MountPoint(path: $0.path, name: $0.lastPathComponent)
        }
        return BrowserState.addressPath(of: folder, locations: locations, boundary: boundary)
            .filter { $0.path != FileItem.ID.computer.rawValue }
    }
}
