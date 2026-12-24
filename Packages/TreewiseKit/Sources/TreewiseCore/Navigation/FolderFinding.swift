/// Finds folders by pieces of their names, beside those shown lately (ADR 0205).
public protocol FolderFinding: Sendable {
    /// The folders whose own name holds at least one of the pieces of `query`, in no
    /// particular order; whether the other pieces fit above it is for the caller to check.
    /// None for a query without a piece of two letters, which would find nearly every folder.
    func folders(matching query: FolderQuery) async -> [FileItem.ID]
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
