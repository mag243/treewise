import Foundation
import Testing
import TreewiseTestSupport

@testable import TreewiseCore

/// The list of the folders in a location that is slow to read (ADR 0218).
@Suite struct FolderCatalogTests: CatalogTesting {
    let disk = SlowDisk()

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
        disk.now += FolderCatalog.oldest + 1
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
        disk.now += FolderCatalog.oldest + 1
        let before = disk.reads.count
        #expect(await names("invoice 2026", in: catalog, below: "invoices") == invoices)
        #expect(disk.reads[before...] == ["invoices"])
    }

    @Test func goToFolderReadsTheWholeLocationAgainAfterAMinute() async throws {
        let catalog = catalog()
        let location = try await disk.tree.item(at: "documents")
        let finder = CatalogFolders(location, in: catalog)
        _ = await finder.folders(matching: FolderQuery("invoices"))
        let first = disk.reads.count
        disk.now += 59
        _ = await finder.folders(matching: FolderQuery("invoices"))
        #expect(disk.reads.count == first)
        disk.now += 2
        _ = await finder.folders(matching: FolderQuery("invoices"))
        #expect(disk.reads.count == 2 * first)
    }

    /// The other is content with an older list than the search under way.
    @Test func aQuestionKeepsWaitingForWhatItAskedWhenAnotherComes() async throws {
        let catalog = catalog()
        _ = await names("i", in: catalog)
        disk.now += FolderCatalog.oldest + 1
        let added = try await disk.tree.addFolder("Invoice 2026 extra", in: "invoices")
        disk.isHeld = true
        let search = Task { await names("invoice 2026", in: catalog) }
        while !disk.isReading { await Task.yield() }
        var other: [FileItem.ID] = []
        let older = catalog.results(
            below: "documents", includesHidden: false, oldest: 10 * FolderCatalog.oldest
        ) { $0.id == "invoices" }
        for await found in older { other = found.items.map(\.id) }
        #expect(other == ["invoices"])
        disk.isHeld = false
        #expect(await search.value == invoices.union([added.name]))
    }

    @Test func aFullListReadsAgainWhatIsInIt() async {
        let catalog = catalog(most: 1)
        _ = await names("i", in: catalog)
        #expect(await catalog.progress.isFull)
        let before = disk.reads.count
        disk.now += FolderCatalog.oldest + 1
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
        await catalog.note([], of: "invoices", readSince: disk.now)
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
        await first.note([], of: "invoices", readSince: disk.now)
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
        disk.now += FolderCatalog.oldest + 1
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
        disk.now += FolderCatalog.oldest + 1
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
        disk.now += FolderCatalog.oldest + 1
        disk.failure = .notFound("documents")
        #expect(await names("invoice 2026", in: catalog) == invoices)
    }

    @Test func aFolderShownElsewhereIsKnownAtOnce() async throws {
        let catalog = catalog()
        _ = await names("i", in: catalog)
        let folder = try await disk.tree.addFolder("Taxes", in: "invoices")
        await catalog.note(
            try await disk.tree.contents(of: "invoices"), of: "invoices", readSince: disk.now)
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

    /// As Go to Folder asks, which has every folder looked through for each letter typed.
    @Test func aFullListEndsAndSaysThereIsMore() async {
        var last = SubfolderSearch.Found()
        let found = catalog(most: 1).results(
            below: "documents", includesHidden: false, readsUnlisted: false
        ) { $0.name.localizedCaseInsensitiveContains("i") }
        for await found in found { last = found }
        #expect(last.isCutShort)
    }

    @Test func goToFolderFindsFoldersAndTheLocationItself() async throws {
        let location = try await disk.tree.item(at: "documents")
        let finder = JoinedFolders([CatalogFolders(location, in: catalog())])
        #expect(await finder.folders(matching: FolderQuery("invoices")) == ["invoices"])
        #expect(await finder.folders(matching: FolderQuery("documents")) == ["documents"])
        #expect(await finder.folders(matching: FolderQuery("i")).isEmpty, "one letter")
    }

    /// The limit is reached while a folder beside it does not answer.
    @Test func aSearchBeyondAFullListEndsAtItsLimitWhileAFolderHangs() async throws {
        let quick = try await disk.tree.addFolder("A", in: "invoices")
        let slow = try await disk.tree.addFolder("B", in: "invoices")
        for number in 1...3 { try await disk.tree.addFolder("Needle \(number)", in: quick.id) }
        let catalog = catalog(most: 1)
        _ = await names("zzz", in: catalog)
        disk.hold([slow.id])
        defer { disk.hold([]) }
        let search = Task { [disk] in
            var last = SubfolderSearch.Found()
            for await found in catalog.results(
                below: "invoices", includesHidden: false, most: 1,
                fits: { $0.name.hasPrefix("Needle") })
            {
                last = found
            }
            return (last.items.count, disk.isReading)
        }
        // Lets go in the end, so that a search that waits for it fails and does not hang.
        let release = Task { [disk] in
            try await Task.sleep(for: .seconds(5))
            disk.hold([])
        }
        let (count, isStillReading) = await search.value
        release.cancel()
        #expect(count == 1)
        #expect(isStillReading, "it did not wait for the folder that hangs")
    }
}
