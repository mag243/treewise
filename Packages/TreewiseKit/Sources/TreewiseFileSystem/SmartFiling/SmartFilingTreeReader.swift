import Foundation
import TreewiseCore
import UniformTypeIdentifiers

/// Walks the folders below one the user pointed at (ADR 0187), by the file system the app
/// browses with, so that what keeps that one inside a folder keeps this too.
public struct SmartFilingTreeReader: SmartFilingTreeReading {
    private let fileSystem: any FileSystemProviding
    private let contentTypes: Set<UTType>

    /// Creates a reader that takes files of exactly `contentTypes` for documents, as uniform
    /// type identifiers: a subtype is none, as source code and logs are plain text to macOS.
    public init(fileSystem: any FileSystemProviding, contentTypes: Set<String>) {
        self.fileSystem = fileSystem
        self.contentTypes = Set(contentTypes.compactMap { UTType($0) })
    }

    public func tree(below folder: FileItem.ID) async throws -> SmartFilingTree {
        var tree = SmartFilingTree()
        var waiting: [(id: FileItem.ID, path: [String])] = [(folder, [])]
        while let next = waiting.popLast() {
            try Task.checkCancellation()
            let items: [FileItem]
            do {
                items = try await fileSystem.contents(of: next.id)
            } catch {
                guard !next.path.isEmpty else { throw error }
                tree.unreadable.append(next.path)
                continue
            }
            tree.folders.append(next.path)
            for item in items where !item.isHidden {
                if item.kind == .folder {
                    let path = next.path + [item.name]
                    waiting.append((item.id, path))
                    if let key = Self.key(of: item) { tree.folderKeys[path] = key }
                } else if item.kind == .file {
                    add(item, in: next.path, to: &tree)
                }
            }
        }
        return tree
    }

    private func add(_ item: FileItem, in path: [String], to tree: inout SmartFilingTree) {
        guard reads(item.name) else {
            let type = (item.name as NSString).pathExtension.lowercased()
            tree.otherTypes[path, default: [:]][type, default: 0] += 1
            return
        }
        guard let file = Self.file(item, in: path) else { return }
        tree.files.append(file)
        if item.isOnlyOnline { tree.onlyOnline.insert(file.key) }
    }

    /// An item's volume and file identifier, nil for one that is gone or has none.
    private static func key(of item: FileItem) -> SmartFilingFile.Key? {
        let url = URL(fileURLWithPath: item.id.rawValue)
        guard
            let number = try? url.resourceValues(forKeys: [.fileIdentifierKey]).fileIdentifier
        else { return nil }
        return SmartFilingFile.Key(volume: item.volume.rawValue, file: number)
    }

    /// Whether a file of this name is a document filing reads by itself.
    public func reads(_ name: String) -> Bool {
        UTType(filenameExtension: (name as NSString).pathExtension).map(contentTypes.contains)
            ?? false
    }

    /// A file as filing keeps track of it, nil for one that is gone or has no identity.
    public static func file(_ item: FileItem, in path: [String]) -> SmartFilingFile? {
        guard let key = key(of: item) else { return nil }
        return SmartFilingFile(
            key: key, folders: path,
            name: item.name, size: item.size ?? 0, modified: item.modified ?? .distantPast)
    }
}
