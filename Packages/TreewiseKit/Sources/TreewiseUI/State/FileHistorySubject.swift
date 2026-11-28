import TreewiseCore

/// The item a history is of (ADR 0153), fixed when it is opened: its history stays with
/// it, whatever the browser shows afterwards, and one window is kept for each.
public struct FileHistorySubject: Hashable, Sendable {
    /// The repository that holds it.
    public let repository: GitRepository
    /// Its path from the repository's top folder; empty for the top folder.
    public let path: String
    /// Whether it is a folder, whose history is that of what it holds.
    public let isFolder: Bool
    /// Its name, for the window's title.
    public let name: String

    /// Creates the subject of a history.
    public init(repository: GitRepository, path: String, isFolder: Bool, name: String) {
        self.repository = repository
        self.path = path
        self.isFolder = isFolder
        self.name = name
    }
}

/// What a history shows the changes of: what is not committed yet, or a commit.
public enum FileHistorySelection: Hashable, Sendable {
    /// The changes on disk against the last commit.
    case uncommitted
    /// The changes the commit with this hash made.
    case commit(GitCommit.ID)
}
