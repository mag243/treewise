/// Finds folders by looking through the user's locations (ADR 0213), for iPadOS and iOS,
/// which keep no index of them. It looks once, at `prepare` or the first question, and answers every
/// next one from what it found; ending its use ends the looking.
public actor FoldersBelow: FolderFinding {
    /// The most folders kept.
    public static let mostFolders = 100_000

    private let roots: [FileItem]
    private let fileSystem: any FileSystemProviding
    private var looking: Task<[FileItem], Never>?

    /// Creates a finder of the folders `roots` and all below them; hidden ones are left out.
    public init(roots: [FileItem], fileSystem: any FileSystemProviding) {
        self.roots = roots
        self.fileSystem = fileSystem
    }

    deinit { looking?.cancel() }

    public func folders(matching query: FolderQuery) async -> [FileItem.ID] {
        guard !query.searchedPieces.isEmpty else { return [] }
        return await all().filter { query.isSearched(in: $0.name) }.map(\.id)
    }

    /// Starts looking before the first question, as when the field opens.
    public func prepare() async { _ = await all() }

    private func all() async -> [FileItem] {
        if let looking { return await looking.value }
        let task = Task.detached(priority: .userInitiated) { [roots, fileSystem] in
            await Self.look(through: roots, of: fileSystem)
        }
        looking = task
        return await task.value
    }

    private static func look(
        through roots: [FileItem], of fileSystem: any FileSystemProviding
    ) async -> [FileItem] {
        var seen = Set(roots.map(\.id))
        var folders = roots
        let matcher = SearchMatcher(
            SearchCriteria(kind: .folder), now: .now, calendar: .current)
        for root in roots {
            let results = SubfolderSearch(fileSystem: fileSystem, most: mostFolders)
                .results(below: root.id, matching: matcher, includesHidden: false)
            for await found in results {
                folders += found.items.filter { seen.insert($0.id).inserted }
            }
        }
        return folders
    }
}
