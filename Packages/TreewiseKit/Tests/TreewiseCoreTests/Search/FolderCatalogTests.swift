import Foundation
import Synchronization
import Testing
import TreewiseTestSupport

@testable import TreewiseCore

/// The list of the folders in a location that is slow to read (ADR 0218).
@Suite struct FolderCatalogTests {
    private let disk = SlowDisk()

    private func catalog(
        most: Int = FolderCatalog.mostItems, keeper: (any CatalogKeeping)? = nil
    ) -> FolderCatalog {
        FolderCatalog(
            root: "documents", interval: .zero, most: most, now: { [disk] in disk.now },
            keeper: keeper, read: { [disk] in try await disk.read($0) })
    }

    private func names(
        _ text: String, in catalog: FolderCatalog, below folder: FileItem.ID = "documents"
    ) async -> Set<String> {
        var last = SubfolderSearch.Found()
        for await found in results(text, in: catalog, below: folder) { last = found }
        #expect(last.isWhole)
        return Set(last.items.map(\.name))
    }

    private func results(
        _ text: String, in catalog: FolderCatalog, below folder: FileItem.ID = "documents"
    ) -> AsyncStream<SubfolderSearch.Found> {
        catalog.results(below: folder, includesHidden: false) {
            $0.name.localizedCaseInsensitiveContains(text)
        }
    }

    private let invoices: Set = ["Invoice 2026-08.pdf", "Invoice 2026-09.pdf"]

    @Test func findsWhatAWalkFinds() async {
        let catalog = catalog()
        #expect(await names("invoice 2026", in: catalog) == invoices)
        #expect(await names("invoice 2026", in: catalog, below: "invoices") == invoices)
    }

    @Test func anotherLetterReadsNothingAgain() async {
        let catalog = catalog()
        _ = await names("i", in: catalog)
        let reads = disk.reads
        #expect(Set(reads).count == reads.count, "each folder once")
        #expect(await names("invoice 2026", in: catalog) == invoices)
        #expect(disk.reads == reads)
    }

    @Test func aLetterTypedWhileItReadsStartsNoOtherWalk() async {
        let catalog = catalog()
        disk.isHeld = true
        let first = Task { for await _ in results("in", in: catalog) {} }
        while disk.reads.isEmpty { await Task.yield() }
        first.cancel()
        let second = Task { await names("invoice 2026", in: catalog) }
        for _ in 0..<100 { await Task.yield() }
        disk.isHeld = false
        #expect(await second.value == invoices)
        #expect(Set(disk.reads).count == disk.reads.count, "each folder once")
    }

    @Test func readsSeveralFoldersAtATimeButNoMoreThanItsWidth() async {
        for number in 0..<20 {
            _ = try? await disk.tree.addFolder("Many \(number)", in: "documents")
        }
        _ = await names("i", in: catalog())
        #expect(disk.mostAtOnce > 1)
        #expect(disk.mostAtOnce <= FolderCatalog.width)
    }

    @Test func whatIsKnownIsToldBeforeItIsReadAgain() async {
        let catalog = catalog()
        _ = await names("i", in: catalog)
        disk.now += FolderCatalog.oldestFiles + 1
        disk.isHeld = true
        var answers = results("invoice 2026", in: catalog).makeAsyncIterator()
        #expect(await Set(answers.next()?.items.map(\.name) ?? []) == invoices)
        disk.isHeld = false
        while await answers.next() != nil {}
        #expect(disk.reads.filter { $0 == "invoices" }.count == 2)
    }

    @Test func aSearchReadsOnlyItsOwnFoldersAgain() async {
        let catalog = catalog()
        _ = await names("i", in: catalog)
        disk.now += FolderCatalog.oldestFiles + 1
        let before = disk.reads.count
        #expect(await names("invoice 2026", in: catalog, below: "invoices") == invoices)
        #expect(disk.reads[before...] == ["invoices"])
    }

    @Test func goToFolderReadsAgainOnceADay() async throws {
        let catalog = catalog()
        let location = try await disk.tree.item(at: "documents")
        let finder = CatalogFolders(location, in: catalog)
        _ = await finder.folders(matching: FolderQuery("invoices"))
        let first = disk.reads.count
        disk.now += FolderCatalog.oldestFiles + 1
        _ = await finder.folders(matching: FolderQuery("invoices"))
        #expect(disk.reads.count == first)
        disk.now += FolderCatalog.oldestFolders
        _ = await finder.folders(matching: FolderQuery("invoices"))
        #expect(disk.reads.count == 2 * first)
    }

    /// Go to Folder is content with an older list than a search under way.
    @Test func aQuestionKeepsWaitingForWhatItAskedWhenAnotherComes() async throws {
        let catalog = catalog()
        _ = await names("i", in: catalog)
        disk.now += FolderCatalog.oldestFiles + 1
        let added = try await disk.tree.addFolder("Invoice 2026 extra", in: "invoices")
        disk.isHeld = true
        let search = Task { await names("invoice 2026", in: catalog) }
        while !disk.isReading { await Task.yield() }
        let location = try await disk.tree.item(at: "documents")
        let folders = CatalogFolders(location, in: catalog)
        #expect(await folders.folders(matching: FolderQuery("invoices")) == ["invoices"])
        disk.isHeld = false
        #expect(await search.value == invoices.union([added.name]))
    }

    @Test func aFullListReadsAgainWhatIsInIt() async {
        let catalog = catalog(most: 1)
        _ = await names("i", in: catalog)
        #expect(await catalog.progress.isFull)
        let before = disk.reads.count
        disk.now += FolderCatalog.oldestFiles + 1
        _ = await names("i", in: catalog)
        #expect(disk.reads.count > before)
    }

    @Test func tellsHowFarItIsAndKeepsThat() async {
        let keeper = MemoryKeeper()
        let first = catalog(keeper: keeper)
        #expect(await first.progress.folders == 0)
        #expect(disk.reads.isEmpty, "asking reads nothing")
        disk.isHeld = true
        let search = Task { await names("i", in: first) }
        while !disk.isReading { await Task.yield() }
        #expect(await first.progress.isReading)
        #expect(await first.progress.endedAt == nil)
        disk.isHeld = false
        _ = await search.value
        let progress = await first.progress
        #expect(progress.folders == disk.reads.count)
        #expect(!progress.isReading)
        #expect(progress.endedAt == disk.now)
        await first.keep()
        #expect(await catalog(keeper: keeper).progress == progress)
    }

    @Test func aFolderTheUserOpenedStartsNoReading() async {
        let catalog = catalog()
        await catalog.note([], of: "invoices")
        let progress = await catalog.progress
        #expect(progress.folders == 1)
        #expect(!progress.hasStarted)
        #expect(!progress.isReading)
    }

    @Test func aReadingCutOffIsKeptAsStarted() async {
        let keeper = MemoryKeeper()
        let first = catalog(keeper: keeper)
        disk.isHeld = true
        let search = Task { await names("i", in: first) }
        while !disk.isReading { await Task.yield() }
        await first.note([], of: "invoices")
        await first.keep()
        let progress = await catalog(keeper: keeper).progress
        #expect(progress.hasStarted)
        #expect(progress.endedAt == nil)
        disk.isHeld = false
        _ = await search.value
    }

    @Test func aFolderThatCannotBeReadKeepsWhatWasKnown() async {
        let catalog = catalog()
        _ = await names("i", in: catalog)
        disk.now += FolderCatalog.oldestFiles + 1
        disk.failure = .notReadable("invoices")
        #expect(await names("invoice 2026", in: catalog) == invoices)
        disk.failure = nil
        disk.now += FolderCatalog.retryAfter + 1
        let before = disk.reads.count
        _ = await names("i", in: catalog)
        #expect(disk.reads.count > before, "it is tried again")
    }

    @Test func aFolderThatIsGoneLeavesWithAllBelowIt() async {
        let catalog = catalog()
        _ = await names("i", in: catalog)
        disk.tree.remove("invoices")
        disk.now += FolderCatalog.oldestFiles + 1
        #expect(await names("invoice", in: catalog).isEmpty)
    }

    @Test func aFolderFoundToBeGoneIsLookedUpInTheFolderItWasIn() async {
        let catalog = catalog()
        _ = await names("i", in: catalog)
        disk.tree.remove("invoices")
        await catalog.markChanged("invoices")
        #expect(await names("invoice", in: catalog).isEmpty)
    }

    @Test func aLocationOutOfReachKeepsItsList() async {
        let catalog = catalog()
        _ = await names("i", in: catalog)
        disk.now += FolderCatalog.oldestFiles + 1
        disk.failure = .notFound("documents")
        #expect(await names("invoice 2026", in: catalog) == invoices)
    }

    @Test func aFolderShownElsewhereIsKnownAtOnce() async throws {
        let catalog = catalog()
        _ = await names("i", in: catalog)
        let folder = try await disk.tree.addFolder("Taxes", in: "invoices")
        await catalog.note(try await disk.tree.contents(of: "invoices"), of: "invoices")
        #expect(await names("taxes", in: catalog) == [folder.name])
    }

    @Test func aFolderTreewiseChangedIsReadAgain() async throws {
        let catalog = catalog()
        _ = await names("i", in: catalog)
        try await disk.tree.addFolder("Taxes", in: "invoices")
        #expect(await names("taxes", in: catalog).isEmpty)
        await catalog.markChanged("invoices")
        #expect(await names("taxes", in: catalog) == ["Taxes"])
    }

    @Test func theNextRunAnswersFromWhatWasKept() async {
        let keeper = MemoryKeeper()
        let first = catalog(keeper: keeper)
        _ = await names("i", in: first)
        await first.keep()
        let reads = disk.reads
        #expect(await names("invoice 2026", in: catalog(keeper: keeper)) == invoices)
        #expect(disk.reads == reads)
    }

    @Test func aWalkThatWasCutOffGoesOnWhereItWas() async throws {
        let keeper = MemoryKeeper()
        let top = try await disk.tree.contents(of: "documents")
        await keeper.write(
            CatalogRecord(
                root: "documents", folders: [.init(id: "documents", readAt: disk.now, items: top)]))
        #expect(await names("invoice 2026", in: catalog(keeper: keeper)) == invoices)
        #expect(!disk.reads.contains("documents"))
        #expect(disk.reads.contains("invoices"))
    }

    @Test func aFullListEndsAndSaysThereIsMore() async {
        var last = SubfolderSearch.Found()
        for await found in results("i", in: catalog(most: 1)) { last = found }
        #expect(last.isCutShort)
    }

    @Test func goToFolderFindsFoldersAndTheLocationItself() async throws {
        let location = try await disk.tree.item(at: "documents")
        let finder = JoinedFolders([CatalogFolders(location, in: catalog())])
        #expect(await finder.folders(matching: FolderQuery("invoices")) == ["invoices"])
        #expect(await finder.folders(matching: FolderQuery("documents")) == ["documents"])
        #expect(await finder.folders(matching: FolderQuery("i")).isEmpty, "one letter")
    }
}

/// Keeps a list in memory.
private actor MemoryKeeper: CatalogKeeping {
    private var record: CatalogRecord?
    func read() -> CatalogRecord? { record }
    func write(_ record: CatalogRecord) { self.record = record }
}

/// The standard fixture as a disk that is slow: it can hold its readings, fail them and move
/// the time on.
private final class SlowDisk: Sendable {
    private struct State {
        var reads: [FileItem.ID] = []
        var underWay = 0
        var mostAtOnce = 0
        var isHeld = false
        var failure: FileSystemError?
        var now = Date(timeIntervalSinceReferenceDate: 0)
    }

    let tree = ChangingFileSystem()
    private let state = Mutex(State())

    var reads: [FileItem.ID] { state.withLock { $0.reads } }
    var isReading: Bool { state.withLock { $0.underWay > 0 } }
    var mostAtOnce: Int { state.withLock { $0.mostAtOnce } }
    var isHeld: Bool {
        get { state.withLock { $0.isHeld } }
        set { state.withLock { $0.isHeld = newValue } }
    }
    var failure: FileSystemError? {
        get { state.withLock { $0.failure } }
        set { state.withLock { $0.failure = newValue } }
    }
    var now: Date {
        get { state.withLock { $0.now } }
        set { state.withLock { $0.now = newValue } }
    }

    func read(_ folder: FileItem.ID) async throws -> [FileItem] {
        state.withLock { state in
            state.reads.append(folder)
            state.underWay += 1
            state.mostAtOnce = max(state.mostAtOnce, state.underWay)
        }
        defer { state.withLock { $0.underWay -= 1 } }
        for _ in 0..<10 { await Task.yield() }
        while isHeld { await Task.yield() }
        if let failure { throw failure }
        return try await tree.contents(of: folder)
    }
}
