/// Finds folders by pieces of their names, beside those shown lately (ADR 0205).
public protocol FolderFinding: Sendable {
    /// The folders whose own name holds at least one of the pieces of `query`, in no
    /// particular order; whether the other pieces fit above it is for the caller to check.
    /// None for a query without a piece of two letters, which would find nearly every folder.
    func folders(matching query: FolderQuery) async -> [FileItem.ID]

    /// The same folders as they are found: each time all so far. It ends when all were
    /// looked at; ending the iteration ends the question.
    func results(matching query: FolderQuery) -> AsyncStream<[FileItem.ID]>
}

extension FolderFinding {
    /// All at once, for a finder that knows them all.
    public func results(matching query: FolderQuery) -> AsyncStream<[FileItem.ID]> {
        AsyncStream { continuation in
            let answer = Task {
                continuation.yield(await folders(matching: query))
                continuation.finish()
            }
            continuation.onTermination = { _ in answer.cancel() }
        }
    }
}

extension FolderQuery {
    /// The least letters of a piece that is searched for.
    private static let leastLetters = 2

    /// The pieces long enough to search for.
    public var searchedPieces: [String] {
        isPath ? [] : pieces.filter { $0.count >= Self.leastLetters }
    }

    /// Whether `name` holds a piece long enough to search for.
    public func isSearched(in name: String) -> Bool {
        searchedPieces.contains { !FolderQuery($0).marks(in: name).isEmpty }
    }
}
