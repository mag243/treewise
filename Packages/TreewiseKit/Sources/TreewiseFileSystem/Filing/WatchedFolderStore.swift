import Foundation
import TreewiseCore
import os

/// Keeps which folders of this Mac Treewise watches, in Treewise's own folder: they are of
/// each Mac and do not go along to others (ADR 0186).
public actor WatchedFolderStore {
    private static let logger = Logger(
        subsystem: LogSubsystem.name, category: "WatchedFolderStore")
    /// The name of the file.
    public static let fileName = "watched-folders.json"

    private let file: URL
    private let resolver: any BookmarkResolving
    private var folders: [WatchedFolder]?

    /// Creates a store that keeps its file in `directory`.
    public init(directory: URL, resolver: any BookmarkResolving = SystemBookmarkResolver()) {
        file = directory.appendingPathComponent(Self.fileName)
        self.resolver = resolver
    }

    /// The watched folders, each at the place it is now: one moved or renamed is found by its
    /// bookmark.
    public func all() -> [WatchedFolder] {
        var all = load()
        var changed = false
        for index in all.indices where !Self.isFolder(all[index].path) {
            guard let bookmark = all[index].bookmark,
                let url = try? resolver.resolve(bookmark).url, Self.isFolder(url.path)
            else { continue }
            all[index].path = url.path
            changed = true
        }
        if changed { save(all) }
        return all
    }

    /// Adds a folder, or replaces the one with its id. A folder at the same path counts as
    /// the same one, so that a folder is watched once.
    public func keep(_ folder: WatchedFolder) {
        var all = load()
        var kept = folder
        if kept.bookmark == nil {
            kept.bookmark = try? resolver.bookmarkData(for: URL(fileURLWithPath: folder.path))
        }
        if let index = all.firstIndex(where: { $0.id == folder.id || $0.path == folder.path }) {
            all[index] = kept
        } else {
            all.append(kept)
        }
        save(all)
    }

    /// Stops watching a folder.
    public func remove(_ id: UUID) {
        save(load().filter { $0.id != id })
    }

    private static func isFolder(_ path: String) -> Bool {
        var isFolder: ObjCBool = false
        return FileManager.default.fileExists(atPath: path, isDirectory: &isFolder)
            && isFolder.boolValue
    }

    private func load() -> [WatchedFolder] {
        if let folders { return folders }
        var read: [WatchedFolder] = []
        if let data = try? Data(contentsOf: file) {
            do {
                read = try JSONDecoder().decode([WatchedFolder].self, from: data)
            } catch {
                Self.logger.error("Watched folders unreadable: \(error.localizedDescription)")
            }
        }
        folders = read
        return read
    }

    private func save(_ all: [WatchedFolder]) {
        folders = all
        do {
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(all).write(to: file, options: .atomic)
        } catch {
            Self.logger.error("Watched folders not saved: \(error.localizedDescription)")
        }
    }
}
