/// What is below a folder the user pointed at, or is about to (ADR 0186): its folders, the
/// documents in them and how many other files there are, by their extensions.
public struct SmartFilingTree: Hashable, Sendable {
    /// The folders, each by its path below the folder pointed at, which is the empty one.
    public var folders: [[String]]
    /// The documents of a type Treewise reads.
    public var files: [SmartFilingFile]
    /// The documents that are not on this Mac, which Treewise does not download to read.
    public var onlyOnline: Set<SmartFilingFile.Key>
    /// The folders that could not be read.
    public var unreadable: [[String]]
    /// Per folder how many files of other types are in it, by extension in lower case.
    public var otherTypes: [[String]: [String: Int]]
    /// The folders' file identifiers, by their paths, so one renamed is known again
    /// (ADR 0189).
    public var folderKeys: [[String]: SmartFilingFile.Key] = [:]

    /// Describes a tree.
    public init(
        folders: [[String]] = [], files: [SmartFilingFile] = [],
        onlyOnline: Set<SmartFilingFile.Key> = [], unreadable: [[String]] = [],
        otherTypes: [[String]: [String: Int]] = [:]
    ) {
        self.folders = folders
        self.files = files
        self.onlyOnline = onlyOnline
        self.unreadable = unreadable
        self.otherTypes = otherTypes
    }
}

/// Finds what is below a folder.
public protocol SmartFilingTreeReading: Sendable {
    /// What is below `folder`.
    ///
    /// - Throws: when `folder` itself cannot be read; a folder in it that cannot is in the
    ///   tree's `unreadable`.
    func tree(below folder: FileItem.ID) async throws -> SmartFilingTree
}

/// Reports changes anywhere below a folder.
public protocol FolderTreeWatching: Sendable {
    /// An element for each batch of changes below `folder`; it ends when the folder cannot be
    /// watched.
    func changes(below folder: FileItem.ID) -> AsyncStream<Void>
}
