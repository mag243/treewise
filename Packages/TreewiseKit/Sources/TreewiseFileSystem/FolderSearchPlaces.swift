import Foundation
import UniformTypeIdentifiers

/// Where Go to Folder looks for folders (ADR 0205): the user's own folders, the cloud folders
/// and the other drives. Nearly all folders on a Mac are in Library, which is not looked in.
struct FolderSearchPlaces: Sendable {
    private static let library = "Library"
    private static let separator: Character = "/"

    /// The folders searched, those in them included.
    let roots: [String]

    /// - Parameters:
    ///   - home: the home folder's path.
    ///   - homeFolders: the names of the folders directly in it.
    ///   - cloud: the paths of the cloud folders, which macOS keeps in Library.
    ///   - volumes: where the volumes are mounted.
    init(home: String, homeFolders: [String], cloud: [String], volumes: [String]) {
        let own = homeFolders.filter { $0 != Self.library && !$0.hasPrefix(".") }
        roots =
            own.map { "\(home)/\($0)" } + cloud
            + volumes.filter { $0 != String(Self.separator) }
    }

    /// Whether the folder at `path` is offered: in one of the roots, and below it nothing
    /// hidden and no package, such as an app or a photo library.
    func offers(_ path: String) -> Bool {
        roots.contains { root in
            if path == root { return true }
            guard path.hasPrefix(root + String(Self.separator)) else { return false }
            return path.dropFirst(root.count).split(separator: Self.separator).allSatisfy {
                !$0.hasPrefix(".") && !Self.isPackage(String($0))
            }
        }
    }

    private static func isPackage(_ name: String) -> Bool {
        let suffix = (name as NSString).pathExtension
        guard !suffix.isEmpty else { return false }
        return UTType(filenameExtension: suffix, conformingTo: .package).map { !$0.isDynamic }
            ?? false
    }
}
