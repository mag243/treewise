/// The folders a window showed last, for Go to Folder (ADR 0205): the newest first. Only
/// which folders and in what order is kept, not when or how often.
///
/// Invariant: `folders` holds no folder twice and at most `limit` folders.
public struct RecentFolders: Equatable, Sendable {
    /// How many folders are kept.
    public static let limit = 200

    /// The folders, the newest first.
    public private(set) var folders: [FileItem.ID]

    /// Creates the list from folders kept before, keeping the first of any duplicates and
    /// at most `limit`.
    public init(folders: [FileItem.ID] = []) {
        var seen: Set<FileItem.ID> = []
        self.folders = Array(folders.filter { seen.insert($0).inserted }.prefix(Self.limit))
    }

    /// Records that a window shows `folder`. This Mac is always in the sidebar and no folder
    /// to look for.
    public mutating func record(_ folder: FileItem.ID) {
        guard folder != .computer, folders.first != folder else { return }
        folders.removeAll { $0 == folder }
        folders.insert(folder, at: 0)
        if folders.count > Self.limit { folders.removeLast(folders.count - Self.limit) }
    }

    /// Forgets every folder.
    public mutating func clear() { folders = [] }
}
