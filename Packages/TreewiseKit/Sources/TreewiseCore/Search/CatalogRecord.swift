import Foundation

/// What a `FolderCatalog` keeps between two runs of the app (ADR 0218): the folders it has
/// read. Those it had still to read follow from it, so a walk goes on where it was.
public struct CatalogRecord: Sendable, Equatable {
    /// One folder that was read.
    public struct Folder: Sendable, Equatable {
        public let id: FileItem.ID
        /// When it was read; nil when something in it changed since.
        public let readAt: Date?
        public let items: [FileItem]

        /// Creates a folder that was read.
        public init(id: FileItem.ID, readAt: Date?, items: [FileItem]) {
            self.id = id
            self.readAt = readAt
            self.items = items
        }
    }

    /// The location's own folder.
    public let root: FileItem.ID
    public let folders: [Folder]

    /// Creates a record of the location `root`.
    public init(root: FileItem.ID, folders: [Folder]) {
        self.root = root
        self.folders = folders
    }
}

/// Keeps the list of one location between two runs of the app.
public protocol CatalogKeeping: Sendable {
    /// What was kept, or nil when there is nothing that can be used.
    func read() async -> CatalogRecord?
    /// Keeps `record` in place of what was kept.
    func write(_ record: CatalogRecord) async
}
