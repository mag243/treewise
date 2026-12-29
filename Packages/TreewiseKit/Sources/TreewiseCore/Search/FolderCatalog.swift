import Foundation

/// The list of what is in the folders of one location that is slow to read, as one in a
/// cloud drive (ADR 0218). Questions are answered from it at once and told more while it
/// reads on, several folders at a time.
///
/// Invariant: a location is walked by one round at a time, however many questions there are,
/// and a folder that could not be read keeps what was known of it.
public actor FolderCatalog {
    /// How far the list is, for Settings.
    public struct Progress: Sendable, Equatable {
        /// How many folders were read.
        public let folders: Int
        /// Whether a question had it read; folders the user opened are in it before that.
        public let hasStarted: Bool
        public let isReading: Bool
        /// Whether it holds the most it keeps, so folders may be missing.
        public let isFull: Bool
        /// When it last ended reading; nil while the first reading has not ended.
        public let endedAt: Date?
    }

    /// Reads the items of one folder.
    public typealias Reading = @Sendable (FileItem.ID) async throws -> [FileItem]

    /// How many folders are read at the same time.
    public static let width = 6
    /// How old what is known of the files in a folder may be before a search there has it
    /// read again.
    public static let oldestFiles: TimeInterval = 3600
    /// The same for the names of folders, which change less often, for Go to Folder.
    public static let oldestFolders: TimeInterval = 24 * 3600
    /// How long a folder that could not be read is left alone.
    public static let retryAfter: TimeInterval = 60
    /// How long another letter typed goes by the limits of the letter before.
    static let keepsLimits: TimeInterval = 60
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
    var isTakenUp = false
    /// What was learned before the kept list was taken up, in that order.
    var early: [CatalogNews] = []
    /// Whether something was read since the list was kept.
    var hasNews = false
    var isKeeping = false
    var lastKept = Date.distantPast
    var known = FolderListings()
    /// The folders to read: those below the folder asked about last, then the others.
    var near = WaitingFolders()
    private var rest = WaitingFolders()
    var underWay: [FileItem.ID: Reader] = [:]
    var failed: [FileItem.ID: Date] = [:]
    /// When Treewise changed a folder that was not read since.
    var changedAt: [FileItem.ID: Date] = [:]
    private var asked: Asked?
    private var readsHidden = false
    /// Whether this round read a folder.
    private var hasRead = false
    /// Whether a question had the location read, in this run or one before.
    var hasStarted = false
    /// When the reading last ended, with something read.
    var endedAt: Date?
    private var listeners: [UUID: AsyncStream<Void>.Continuation] = [:]

    /// A folder being read.
    struct Reader {
        var isNear: Bool
        let dueBefore: Date
        let began: Date
        /// The version of what was known as the reading began.
        let version: Int?
        /// Whether the folder changed since, which a folder without a version cannot tell.
        var isOutdated = false
    }

    /// What was asked last, and what is new enough for it.
    private struct Asked {
        let folder: FileItem.ID
        let oldest: TimeInterval
        let limits: CatalogLimits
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

    // MARK: - Reading

    var isWalking: Bool { !underWay.isEmpty || !near.isEmpty || !rest.isEmpty }

    /// Reads what is not known, or older than `oldest`, below `folder` first, and then what is
    /// not known in the rest of the location. A round under way goes on, and only takes
    /// another folder first. Returns what is new enough, which stays the same for the next
    /// letters typed.
    func refresh(
        from folder: FileItem.ID, includesHidden: Bool, oldest: TimeInterval
    ) -> CatalogLimits {
        let limits = CatalogLimits(
            dueBefore: now().addingTimeInterval(-oldest),
            retryBefore: now().addingTimeInterval(-Self.retryAfter))
        if isWalking, let asked, asked.folder == folder, asked.oldest == oldest,
            limits.dueBefore.timeIntervalSince(asked.limits.dueBefore) < Self.keepsLimits,
            readsHidden || !includesHidden
        {
            return asked.limits
        }
        hasStarted = true
        readsHidden = includesHidden || (isWalking && readsHidden)
        let dueBefore = limits.dueBefore
        asked = Asked(folder: folder, oldest: oldest, limits: limits)
        var first = WaitingFolders()
        first.add(due(below: folder, isNear: true, dueBefore: dueBefore), dueBefore: dueBefore)
        // What another question still waits for.
        first.add(near)
        near = first
        rest = WaitingFolders()
        rest.add(
            due(below: root, isNear: false, dueBefore: .distantPast), dueBefore: .distantPast)
        readNext()
        return limits
    }

    /// The folders to read from `start` on; those being read there go first from now on too.
    private func due(
        below start: FileItem.ID, isNear: Bool, dueBefore: Date
    ) -> [FileItem.ID] {
        var due: [FileItem.ID] = []
        let limits = limits(dueBefore: dueBefore)
        let state = state
        known.visit(from: start, includesHidden: readsHidden) { folder, listing in
            if isNear { underWay[folder]?.isNear = true }
            if underWay[folder] == nil, state.isOpen(folder, listing, limits) {
                due.append(folder)
            }
            return true
        }
        return due
    }

    private func isDue(_ folder: FileItem.ID, before date: Date) -> Bool {
        underWay[folder] == nil && state.isOpen(folder, known[folder], limits(dueBefore: date))
    }

    /// What was tried within `retryAfter` is left alone now.
    private func limits(dueBefore: Date) -> CatalogLimits {
        CatalogLimits(
            dueBefore: dueBefore, retryBefore: now().addingTimeInterval(-Self.retryAfter))
    }

    /// Starts reading as many folders as may be read at the same time. A full list only
    /// reads again what is in it.
    func readNext() {
        while underWay.count < Self.width {
            let isNear = !near.isEmpty
            guard let next = near.take() ?? rest.take() else { return }
            let folder = next.folder
            guard isDue(folder, before: next.dueBefore), !isFull || known[folder] != nil
            else { continue }
            underWay[folder] = Reader(
                isNear: isNear, dueBefore: next.dueBefore, began: now(),
                version: known[folder]?.version)
            Task { [weak self, read] in
                let result: Result<[FileItem], any Error>
                do { result = .success(try await read(folder)) } catch { result = .failure(error) }
                await self?.take(result, of: folder)
            }
        }
    }

    private var isFull: Bool { known.count >= most }

    private func take(_ result: Result<[FileItem], any Error>, of folder: FileItem.ID) {
        guard let reader = underWay.removeValue(forKey: folder) else { return }
        if reader.isOutdated || known[folder]?.version != reader.version {
            // Something newer is known than what this reading began with.
            near.add([folder], dueBefore: reader.dueBefore)
        } else {
            switch result {
            case .success(let items):
                set(items, of: folder, readSince: reader.began)
                wait(for: items, isNear: reader.isNear, dueBefore: reader.dueBefore)
                hasRead = true
            case .failure(let error): takeFailure(error, of: folder)
            }
        }
        readNext()
        if !isWalking, hasRead { (endedAt, hasRead) = (now(), false) }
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
        near.add([parent], dueBefore: .distantPast)
    }

    func wait(for items: [FileItem], isNear: Bool, dueBefore: Date) {
        let folders = items.filter {
            FolderListings.goesInto($0, includesHidden: readsHidden)
                && isDue($0.id, before: dueBefore)
        }.map(\.id).sorted { $0.rawValue < $1.rawValue }
        if isNear {
            near.add(folders, dueBefore: dueBefore)
        } else {
            rest.add(folders, dueBefore: dueBefore)
        }
    }

    // MARK: - Questions

    /// What `fits` in `folder` and below it, nearest first: each time all of it so far. It
    /// ends when every folder there was read, or cannot be now. Ending the iteration ends the
    /// question; the reading goes on. What is older than `oldest` is read again. Where the list
    /// is full, `readsUnlisted` has the folders it does not hold read for this question alone.
    public nonisolated func results(
        below folder: FileItem.ID, includesHidden: Bool,
        oldest: TimeInterval = FolderCatalog.oldestFiles, most: Int = SubfolderSearch.mostResults,
        readsUnlisted: Bool = true, fits: @escaping @Sendable (FileItem) -> Bool
    ) -> AsyncStream<SubfolderSearch.Found> {
        AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let question = CatalogQuestion(
                folder: folder, includesHidden: includesHidden, most: most,
                readsUnlisted: readsUnlisted, fits: fits)
            let answer = Task.detached(priority: .userInitiated) {
                await self.answer(question, oldest: oldest) { continuation.yield($0) }
                continuation.finish()
            }
            continuation.onTermination = { _ in answer.cancel() }
        }
    }

    private nonisolated func answer(
        _ asked: CatalogQuestion, oldest: TimeInterval,
        _ tell: (SubfolderSearch.Found) -> Void
    ) async {
        var question = asked
        await takeUp()
        let limits = await refresh(
            from: question.folder, includesHidden: question.includesHidden, oldest: oldest)
        for await _ in await news() {
            let answer = question.answer(from: await state, limits: limits)
            guard !Task.isCancelled else { return }
            if answer.isNew || answer.isLast { tell(answer.found) }
            if answer.isLast {
                return await search(answer.unlisted, for: question, after: answer.found, tell)
            }
            if interval > .zero { try? await Task.sleep(for: interval) }
        }
    }

    /// Adds what fits in the folders a full list does not hold to `found`.
    private nonisolated func search(
        _ folders: [FileItem.ID], for question: CatalogQuestion,
        after found: SubfolderSearch.Found, _ tell: (SubfolderSearch.Found) -> Void
    ) async {
        guard !folders.isEmpty else { return }
        var found = found
        var lastTold = ContinuousClock.now
        await UnlistedFolders(read: read, includesHidden: question.includesHidden)
            .walk(from: folders) { items in
                found.items += items.filter(question.fits)
                if found.items.count > question.most {
                    found.items = Array(found.items.prefix(question.most))
                    found.isCutShort = true
                } else if ContinuousClock.now - lastTold >= interval {
                    tell(found)
                    lastTold = .now
                }
                return !found.isCutShort
            }
        if !Task.isCancelled { tell(found) }
    }

    /// How far the list is, once what was kept is taken up; it reads no folder for that.
    public var progress: Progress {
        get async {
            await takeUp()
            return Progress(
                folders: known.listings.count, hasStarted: hasStarted, isReading: isWalking,
                isFull: isFull, endedAt: endedAt)
        }
    }

    /// What a question looks at.
    private var state: CatalogState {
        CatalogState(known: known, failed: failed, isWalking: isWalking, isFull: isFull)
    }

    /// Tells once at the start and then whenever something was read.
    func news() -> AsyncStream<Void> {
        let id = UUID()
        let (stream, continuation) = AsyncStream<Void>.makeStream(
            bufferingPolicy: .bufferingNewest(1))
        listeners[id] = continuation
        continuation.onTermination = { [weak self] _ in Task { await self?.leave(id) } }
        continuation.yield()
        return stream
    }

    private func leave(_ id: UUID) { listeners[id] = nil }

    func tellListeners() {
        for listener in listeners.values { listener.yield() }
    }
}
