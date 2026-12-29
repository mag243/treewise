/// The lists of every location that has one (ADR 0218), for whoever knows only a folder.
public struct FolderCatalogs: Sendable {
    /// One for each location; a location inside another has none of its own.
    public let all: [FolderCatalog]
    private let isInside: @Sendable (FileItem.ID, FileItem.ID) -> Bool

    /// - Parameter isInside: whether the first folder is the second, or below it.
    public init(
        _ all: [FolderCatalog],
        isInside: @escaping @Sendable (_ folder: FileItem.ID, _ location: FileItem.ID) -> Bool
    ) {
        self.all = all
        self.isInside = isInside
    }

    /// The list that `folder` is in, if its location has one.
    public func holding(_ folder: FileItem.ID) -> FolderCatalog? {
        all.first { isInside(folder, $0.root) }
    }

    /// Tells each list what changed in its location.
    public func note(_ change: CatalogChange) async {
        for catalog in all {
            let own = CatalogChange(
                folders: change.folders.filter { isInside($0, catalog.root) },
                gone: change.gone.filter { isInside($0, catalog.root) },
                arrived: change.arrived.filter { isInside($0.id, catalog.root) })
            guard !own.folders.isEmpty || !own.gone.isEmpty || !own.arrived.isEmpty else {
                continue
            }
            await catalog.note(own)
        }
    }
}

/// Finds the folders of one location through its list, for Go to Folder (ADR 0218).
public struct CatalogFolders: FolderFinding {
    private let catalog: FolderCatalog
    private let location: FileItem

    /// Creates a finder of `location`, whose list is `catalog`, and all folders below it.
    public init(_ location: FileItem, in catalog: FolderCatalog) {
        self.location = location
        self.catalog = catalog
    }

    public func folders(matching query: FolderQuery) async -> [FileItem.ID] {
        var found: [FileItem.ID] = []
        for await all in results(matching: query) { found = all }
        return found
    }

    public func results(matching query: FolderQuery) -> AsyncStream<[FileItem.ID]> {
        guard !query.searchedPieces.isEmpty else { return AsyncStream { $0.finish() } }
        let own = query.isSearched(in: location.name) ? [location.id] : []
        let found = catalog.results(
            below: location.id, includesHidden: false, oldest: FolderCatalog.oldestFolders,
            most: FoldersBelow.mostFolders, readsUnlisted: false
        ) { SearchKind.folder.matches($0) && query.isSearched(in: $0.name) }
        return AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let answer = Task {
                for await found in found { continuation.yield(own + found.items.map(\.id)) }
                continuation.finish()
            }
            continuation.onTermination = { _ in answer.cancel() }
        }
    }
}
