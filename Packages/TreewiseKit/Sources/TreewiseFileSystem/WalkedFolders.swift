import Foundation
import TreewiseCore

/// Finds folders by looking through `roots` (ADR 0205), for a run confined to a fixture or to
/// the sandbox volumes, which Spotlight does not know.
public struct WalkedFolders: FolderFinding {
    private let roots: [URL]

    public init(roots: [URL]) { self.roots = roots }

    public func folders(matching query: FolderQuery) async -> [FileItem.ID] {
        guard !query.searchedPieces.isEmpty else { return [] }
        return roots.flatMap { folders(in: $0) }
            .filter { query.isSearched(in: $0.lastPathComponent) }
            .map { FileItem.ID($0.path) }
    }

    private func folders(in root: URL) -> [URL] {
        let found = FileManager.default.enumerator(
            at: root, includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles, .skipsPackageDescendants])
        return (found?.compactMap { $0 as? URL } ?? []).filter {
            (try? $0.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true
        }
    }
}
