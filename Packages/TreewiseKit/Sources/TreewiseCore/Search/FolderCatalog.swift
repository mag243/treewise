import Foundation

/// The list of what is in the folders of one location that is slow to read, as one in a
/// cloud drive (ADR 0218). Questions are answered from it at once and told more while it
/// reads on, several folders at a time.
///
/// Invariant: a location is walked by one round at a time, however many questions there are,
/// and a folder that could not be read keeps what was known of it.
public actor FolderCatalog {
    /// Reads the items of one folder.
    public typealias Reading = @Sendable (FileItem.ID) async throws -> [FileItem]

    /// How many folders are read at the same time.
    public static let width = 6
    /// How old what is known of a folder may be before a question has it read again.
    public static let oldest: TimeInterval = 3600
    /// How long a folder that could not be read is left alone.
    public static let retryAfter: TimeInterval = 60
    /// The most items kept, for the memory they take.
    public static let mostItems = 200_000

    /// The location's own folder.
    public nonisolated let root: FileItem.ID

    private let read: Reading
    private let interval: Duration
    private let most: Int
    let now: @Sendable () -> Date
    let keeper: (any CatalogKeeping)?
    /// The taking up of what was kept; nil until the first question.
    var takingUp: Task<Void, Never>?
    /// Whether something was read since the list was kept.
    var hasNews = false
    var isKeeping = false
    var lastKept = Date.distantPast
    var known = FolderListings()
    /// The folders to read: those below the folder asked about last, then the others.
    private var near = Waiting()
    private var rest = Waiting()
    private var underWay: [FileItem.ID: Reader] = [:]
    private var failed: [FileItem.ID: Date] = [:]
    private var asked: FileItem.ID?
    private var readsHidden = false
    /// Folders read before this are read again in this round.
    private var dueBefore = Date.distantPast
    private var listeners: [UUID: AsyncStream<Void>.Continuation] = [:]

    /// A folder being read.
    private struct Reader {
        var isNear: Bool
        /// The version of what was known as the reading began.
        let version: Int?
    }

    /// Folders in the order they are read.
    private struct Waiting {
        private var folders: [FileItem.ID] = []
        private var next = 0
        var isEmpty: Bool { next == folders.count }

        init(_ folders: [FileItem.ID] = []) { self.folders = folders }

        mutating func add(_ more: [FileItem.ID]) { folders += more }

        mutating func take() -> FileItem.ID? {
            guard next < folders.count else { return nil }
            defer { next += 1 }
            return folders[next]
        }
    }

    /// Creates an empty list of the folders of `root`. `read` is called for several folders
    /// at a time, and questions are told more once in every `interval`. `keeper` keeps the
    /// list between two runs of the app.
    public init(
        root: FileItem.ID, interval: Duration = SubfolderSearch.standardInterval,
        most: Int = FolderCatalog.mostItems, now: @escaping @Sendable () -> Date = { .now },
        keeper: (any CatalogKeeping)? = nil, read: @escaping Reading
    ) {
        self.root = root
        self.interval = interval
        self.most = most
        self.now = now
        self.keeper = keeper
        self.read = read
    }

    // MARK: - What Treewise learns elsewhere

    /// Takes the items of a folder that was read to show it.
    public func note(_ items: [FileItem], of folder: FileItem.ID) {
        known.set(items, of: folder, at: now())
        failed[folder] = nil
        hasNews = true
        if isWalking { wait(for: items, isNear: true) }
        readNext()
        tellListeners()
    }

    /// Notes that the entries of `folder` changed: it is read again in this round, or in the
    /// next one.
    public func markChanged(_ folder: FileItem.ID) {
        known.markChanged(folder)
        if isWalking { near.add([folder]) }
        readNext()
    }

    // MARK: - Reading

    var isWalking: Bool { !underWay.isEmpty || !near.isEmpty || !rest.isEmpty }

    /// Reads what is not known, or too old, below `folder` first and then in the whole
    /// location. A round under way goes on, and only takes another folder first.
    func refresh(from folder: FileItem.ID, includesHidden: Bool) {
        if isWalking {
            guard folder != asked || (includesHidden && !readsHidden) else { return }
            readsHidden = readsHidden || includesHidden
        } else {
            dueBefore = now().addingTimeInterval(-Self.oldest)
            readsHidden = includesHidden
        }
        asked = folder
        near = Waiting(due(below: folder, isNear: true))
        rest = Waiting(due(below: root, isNear: false))
        readNext()
    }

    /// The folders to read from `start` on; those being read there go first from now on too.
    private func due(below start: FileItem.ID, isNear: Bool) -> [FileItem.ID] {
        var due: [FileItem.ID] = []
        known.visit(from: start, includesHidden: readsHidden) { folder, _ in
            if isNear { underWay[folder]?.isNear = true }
            if isDue(folder) { due.append(folder) }
            return true
        }
        return due
    }

    private func isDue(_ folder: FileItem.ID) -> Bool {
        underWay[folder] == nil && state.isOpen(folder, known[folder])
    }

    /// Starts reading as many folders as may be read at the same time.
    private func readNext() {
        while underWay.count < Self.width, known.count < most {
            let isNear = !near.isEmpty
            guard let folder = near.take() ?? rest.take() else { return }
            guard isDue(folder) else { continue }
            underWay[folder] = Reader(isNear: isNear, version: known[folder]?.version)
            Task { [weak self, read] in
                let result: Result<[FileItem], any Error>
                do { result = .success(try await read(folder)) } catch { result = .failure(error) }
                await self?.take(result, of: folder)
            }
        }
        if known.count >= most { (near, rest) = (Waiting(), Waiting()) }
    }

    private func take(_ result: Result<[FileItem], any Error>, of folder: FileItem.ID) {
        guard let reader = underWay.removeValue(forKey: folder) else { return }
        if known[folder]?.version != reader.version {
            // Something newer is known than what this reading began with.
            if isDue(folder) { near.add([folder]) }
        } else {
            switch result {
            case .success(let items):
                known.set(items, of: folder, at: now())
                failed[folder] = nil
                wait(for: items, isNear: reader.isNear)
            case .failure(let error): takeFailure(error, of: folder)
            }
        }
        readNext()
        tellListeners()
        keepIfDue()
    }

    /// What was known stays. Whether a folder that is not found is gone, or its whole
    /// location is out of reach, the folder it is in tells: that one is read again.
    private func takeFailure(_ error: any Error, of folder: FileItem.ID) {
        failed[folder] = now()
        guard case .notFound = FileSystemError(error), let parent = known.parents[folder]
        else { return }
        known.markChanged(parent)
        near.add([parent])
    }

    private func wait(for items: [FileItem], isNear: Bool) {
        let folders = items.filter {
            FolderListings.goesInto($0, includesHidden: readsHidden) && isDue($0.id)
        }.map(\.id).sorted { $0.rawValue < $1.rawValue }
        if isNear { near.add(folders) } else { rest.add(folders) }
    }

    // MARK: - Questions

    /// What `fits` in `folder` and below it, nearest first: each time all of it so far. It
    /// ends when every folder there was read, or cannot be now. Ending the iteration ends the
    /// question; the reading goes on.
    public nonisolated func results(
        below folder: FileItem.ID, includesHidden: Bool, most: Int = SubfolderSearch.mostResults,
        fits: @escaping @Sendable (FileItem) -> Bool
    ) -> AsyncStream<SubfolderSearch.Found> {
        AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let question = CatalogQuestion(
                folder: folder, includesHidden: includesHidden, most: most, fits: fits)
            let answer = Task.detached(priority: .userInitiated) {
                await self.answer(question) { continuation.yield($0) }
                continuation.finish()
            }
            continuation.onTermination = { _ in answer.cancel() }
        }
    }

    private nonisolated func answer(
        _ asked: CatalogQuestion, _ tell: (SubfolderSearch.Found) -> Void
    ) async {
        var question = asked
        await takeUp()
        await refresh(from: question.folder, includesHidden: question.includesHidden)
        for await _ in await news() {
            let answer = question.answer(from: await state)
            guard !Task.isCancelled else { return }
            if answer.isNew || answer.isLast { tell(answer.found) }
            if answer.isLast { return }
            if interval > .zero { try? await Task.sleep(for: interval) }
        }
    }

    /// What a question looks at.
    private var state: CatalogState {
        CatalogState(
            known: known, dueBefore: dueBefore, failed: failed,
            retryBefore: now().addingTimeInterval(-Self.retryAfter), isWalking: isWalking)
    }

    /// Tells once at the start and then whenever something was read.
    private func news() -> AsyncStream<Void> {
        let id = UUID()
        let (stream, continuation) = AsyncStream<Void>.makeStream(
            bufferingPolicy: .bufferingNewest(1))
        listeners[id] = continuation
        continuation.onTermination = { [weak self] _ in Task { await self?.leave(id) } }
        continuation.yield()
        return stream
    }

    private func leave(_ id: UUID) { listeners[id] = nil }

    private func tellListeners() {
        for listener in listeners.values { listener.yield() }
    }
}
