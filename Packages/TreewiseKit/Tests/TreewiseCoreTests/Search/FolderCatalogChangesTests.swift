import Foundation
import Testing
import TreewiseTestSupport

@testable import TreewiseCore

/// What the list of a slow location makes of changes, of folders that do not answer and of
/// a location larger than it holds (ADR 0218).
@Suite struct FolderCatalogChangesTests: CatalogTesting {
    let disk = SlowDisk()

    /// Whether a search ends by itself within a second; nil when it goes on.
    private func ending(
        _ text: String, in catalog: FolderCatalog, below folder: FileItem.ID
    ) async -> Set<String>? {
        let search = Task { () -> Set<String>? in
            var last = SubfolderSearch.Found()
            for await found in results(text, in: catalog, below: folder) { last = found }
            return Task.isCancelled ? nil : Set(last.items.map(\.name))
        }
        let timer = Task {
            try? await Task.sleep(for: .seconds(1))
            search.cancel()
        }
        defer { timer.cancel() }
        return await search.value
    }

    @Test func aFolderOnlyOpenedLeavesTheKeptListWhole() async throws {
        let keeper = MemoryKeeper()
        let first = catalog(keeper: keeper)
        _ = await names("i", in: first)
        await first.keep()
        let before = await keeper.read()?.folders.count ?? 0
        let second = catalog(keeper: keeper)
        await second.note(
            try await disk.tree.contents(of: "invoices"), of: "invoices", readSince: disk.now)
        await second.keep()
        let after = await keeper.read()
        #expect(after?.folders.count == before)
        #expect(after?.hasStarted == true)
    }

    @Test func aFullListSearchesTheFoldersItDoesNotHold() async throws {
        let catalog = catalog(most: 1)
        _ = await names("i", in: catalog)
        #expect(await names("invoice 2026", in: catalog, below: "invoices") == invoices)
    }

    @Test func aFolderThatKeepsFailingDoesNotKeepASearchGoing() async throws {
        let bad = try await disk.tree.addFolder("Bad", in: "invoices")
        disk.fail([bad.id])
        disk.hold(["manuals"])
        let catalog = catalog()
        #expect(await ending("invoice 2026", in: catalog, below: "invoices") == invoices)
        disk.now += 61
        #expect(await ending("invoice 2026", in: catalog, below: "invoices") == invoices)
        disk.hold([])
    }

    @Test func aSearchDuringALongWalkReadsWhatIsTooOld() async throws {
        disk.hold(["manuals"])
        let catalog = catalog()
        #expect(await ending("invoice 2026", in: catalog, below: "invoices") == invoices)
        disk.now += FolderCatalog.oldestFiles * 10
        let added = try await disk.tree.addFolder("Invoice 2026 extra", in: "invoices")
        let found = await ending("invoice 2026", in: catalog, below: "invoices")
        #expect(found == invoices.union([added.name]))
        disk.hold([])
    }

    @Test func aReplacedFolderDoesNotShowWhatTheOldOneHeld() async throws {
        let catalog = catalog()
        _ = await names("i", in: catalog)
        let old = try await disk.tree.item(at: "invoices")
        disk.tree.remove("invoices")
        disk.tree.add(old)
        try await disk.tree.addFolder("Invoice 2026 new", in: "invoices")
        await catalog.note(CatalogChange(folders: ["documents"], arrived: [old]))
        #expect(await names("invoice 2026", in: catalog) == ["Invoice 2026 new"])
    }

    @Test func aChangeDuringTheFirstReadingIsNotMissed() async throws {
        disk.holdAfter(["invoices"])
        let catalog = catalog()
        let first = Task { await names("i", in: catalog) }
        while !disk.reads.contains("invoices") { await Task.yield() }
        try await Task.sleep(for: .milliseconds(100))
        try await disk.tree.addFolder("Invoice 2026 moved", in: "invoices")
        await catalog.markChanged("invoices")
        disk.holdAfter([])
        _ = await first.value
        #expect(await names("moved", in: catalog) == ["Invoice 2026 moved"])
    }

    @Test func aChangeBeforeTheKeptListIsTakenUpIsNotMissed() async throws {
        let keeper = MemoryKeeper()
        let first = catalog(keeper: keeper)
        _ = await names("i", in: first)
        await first.keep()
        let second = catalog(keeper: keeper)
        try await disk.tree.addFolder("Taxes", in: "invoices")
        await second.markChanged("invoices")
        #expect(await names("taxes", in: second) == ["Taxes"])
    }

    @Test func whatWentAndCameShowsBeforeTheProviderAnswers() async throws {
        let catalog = catalog()
        _ = await names("i", in: catalog)
        disk.isHeld = true
        var came = try await disk.tree.item(at: "inv1")
        came.name = "Renamed 2026.pdf"
        await catalog.note(
            CatalogChange(folders: ["invoices"], gone: ["inv1", "inv2"], arrived: [came]))
        var shown = results("2026", in: catalog, below: "invoices").makeAsyncIterator()
        let names = await shown.next()?.items.map(\.name)
        #expect(names == ["Renamed 2026.pdf"])
        disk.isHeld = false
    }

    /// A folder in it was being read as it went to the Trash, and was not found.
    @Test func whatComesBackIsReadThoughItWasNotFoundJustNow() async throws {
        let outer = try await disk.tree.addFolder("Outer", in: "documents")
        let inner = try await disk.tree.addFolder("Inner", in: outer.id)
        let deepest = try await disk.tree.addFolder("Needle", in: inner.id)
        disk.hold([inner.id])
        let catalog = catalog()
        let first = Task { await names("needle", in: catalog) }
        while !disk.reads.contains(inner.id) { await Task.yield() }
        disk.tree.remove(outer.id)
        await catalog.note(CatalogChange(folders: ["documents"], gone: [outer.id]))
        disk.hold([])
        #expect(await first.value == [])
        for item in [outer, inner, deepest] { disk.tree.add(item) }
        disk.now += 5
        await catalog.note(CatalogChange(folders: ["documents"], arrived: [outer]))
        #expect(await names("needle", in: catalog) == ["Needle"])
    }
}
