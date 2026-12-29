import Foundation

/// Finds folders by looking through the user's locations (ADR 0213), for iPadOS and iOS,
/// which keep no index of them. It looks once, from `start` or the first question on, and
/// answers every question from what it found, telling more as it goes.
///
/// Invariant: a location that does not read quickly, as one in a cloud drive, is not looked
/// through and not found.
public actor FoldersBelow: FolderFinding {
    /// The most folders found in one location.
    public static let mostFolders = 100_000

    private let roots: [FileItem]
    private let fileSystem: any FileSystemProviding
    private let interval: Duration
    private var folders: [FileItem]
    private var seen: Set<FileItem.ID>
    private var looking: Task<Void, Never>?
    private var isDone = false
    /// Those told when there are more folders, or no more to come.
    private var listeners: [UUID: AsyncStream<Void>.Continuation] = [:]

    /// Creates a finder of the folders `roots` and all below them; hidden ones are left out.
    /// It takes up what it found once in every `interval`.
    public init(
        roots: [FileItem], fileSystem: any FileSystemProviding,
        interval: Duration = SubfolderSearch.standardInterval
    ) {
        self.roots = roots.filter { fileSystem.readsQuickly($0.id) }
        self.fileSystem = fileSystem
        self.interval = interval
        folders = self.roots
        seen = Set(self.roots.map(\.id))
    }

    deinit { looking?.cancel() }

    /// Starts looking, as when the field opens, and returns at once.
    public func start() {
        guard looking == nil, !isDone else { return }
        let matcher = SearchMatcher(SearchCriteria(kind: .folder), now: .now, calendar: .current)
        let search = SubfolderSearch(
            fileSystem: fileSystem, interval: interval, most: Self.mostFolders)
        looking = Task { [weak self, roots] in
            for root in roots {
                let results = search.results(
                    below: root.id, matching: matcher, includesHidden: false)
                for await found in results { await self?.take(found.items) }
            }
            await self?.end()
        }
    }

    /// Ends the looking, as when the field closes; what was found stays.
    public func stop() {
        looking?.cancel()
        end()
    }

    public func folders(matching query: FolderQuery) async -> [FileItem.ID] {
        var found: [FileItem.ID] = []
        for await all in results(matching: query) { found = all }
        return found
    }

    public nonisolated func results(matching query: FolderQuery) -> AsyncStream<[FileItem.ID]> {
        AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let answer = Task {
                if !query.searchedPieces.isEmpty {
                    await self.tell(query) { continuation.yield($0) }
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in answer.cancel() }
        }
    }

    /// Tells every folder found that fits, again each time there are more.
    private func tell(_ query: FolderQuery, _ tell: ([FileItem.ID]) -> Void) async {
        start()
        var matches: [FileItem.ID] = []
        var looked = 0
        for await _ in news() {
            let more = folders[looked...].filter { query.isSearched(in: $0.name) }.map(\.id)
            looked = folders.count
            matches += more
            if !more.isEmpty { tell(matches) }
            if isDone { return }
        }
    }

    /// Tells once at the start and then whenever something changed.
    private func news() -> AsyncStream<Void> {
        let id = UUID()
        let (stream, continuation) = AsyncStream<Void>.makeStream(
            bufferingPolicy: .bufferingNewest(1))
        listeners[id] = continuation
        continuation.onTermination = { [weak self] _ in Task { await self?.forget(id) } }
        continuation.yield()
        return stream
    }

    private func forget(_ id: UUID) { listeners[id] = nil }

    private func take(_ items: [FileItem]) {
        guard !isDone else { return }
        folders += items.filter { seen.insert($0.id).inserted }
        for listener in listeners.values { listener.yield() }
    }

    private func end() {
        isDone = true
        for listener in listeners.values { listener.yield() }
    }
}
