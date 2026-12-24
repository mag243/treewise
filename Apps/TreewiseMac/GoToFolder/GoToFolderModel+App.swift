import TreewiseCore
import TreewiseFileSystem
import TreewiseUI

extension GoToFolderModel {
    /// Go to Folder's field for this app: its recent folders, Spotlight's others, and names
    /// as the address bar has them, from the sidebar's `locations` on. `shown` is the folder
    /// open now, which is not offered before typing.
    static func forApp(locations: [FileItem], shown: FileItem.ID?) -> GoToFolderModel {
        let home = LaunchOptions.homeFolder.path
        let reader = LocalFileSystem(locations: LaunchOptions.locations)
        return GoToFolderModel(
            recent: AppServices.settings.recentFolders.folders, shown: shown,
            finder: AppServices.folderFinder,
            names: { FolderPath.crumbs(of: $0, locations: locations).map(\.name) },
            resolve: { text in
                TypedPath.resolve(text, home: home, current: home).map { FileItem.ID($0) }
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
