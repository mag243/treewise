import Synchronization
import Testing
import TreewiseCore
import TreewiseTestSupport

/// The folders in the user's locations, for Go to Folder where no index knows them (ADR 0213).
@Suite struct FoldersBelowTests {
    private let fileSystem = CountingFileSystem()

    private func finder(_ ids: [FileItem.ID] = ["documents"]) async throws -> FoldersBelow {
        var roots: [FileItem] = []
        for id in ids { roots.append(try await fileSystem.item(at: id)) }
        return FoldersBelow(roots: roots, fileSystem: fileSystem)
    }

    @Test func findsFoldersBelowTheLocationsAndTheLocationsThemselves() async throws {
        let finder = try await finder()
        #expect(await finder.folders(matching: FolderQuery("invoices")) == ["invoices"])
        #expect(await finder.folders(matching: FolderQuery("documents")) == ["documents"])
        #expect(await finder.folders(matching: FolderQuery("lease")).isEmpty, "a file")
        #expect(await finder.folders(matching: FolderQuery("i")).isEmpty, "one letter")
    }

    @Test func looksThroughTheFoldersOnce() async throws {
        let finder = try await finder()
        _ = await finder.folders(matching: FolderQuery("invoices"))
        let reads = fileSystem.reads
        #expect(reads > 1)
        _ = await finder.folders(matching: FolderQuery("manuals"))
        #expect(fileSystem.reads == reads)
    }

    @Test func aLocationInsideAnotherGivesItsFoldersOnce() async throws {
        let finder = try await finder(["documents", "invoices"])
        #expect(await finder.folders(matching: FolderQuery("invoices")) == ["invoices"])
    }

    @Test func aLocationInTheCloudIsLeftOut() async throws {
        fileSystem.slow = ["documents"]
        let finder = try await finder(["documents", "projects"])
        #expect(await finder.folders(matching: FolderQuery("invoices")).isEmpty)
        #expect(await finder.folders(matching: FolderQuery("documents")).isEmpty)
        #expect(await finder.folders(matching: FolderQuery("projects")) == ["projects"])
    }

    @Test func tellsWhatItFoundWhileItIsStillLooking() async throws {
        let (finder, held) = try await heldFinder()
        var answers = finder.results(matching: FolderQuery("documents invoices"))
            .makeAsyncIterator()
        #expect(await answers.next() == ["documents"])
        await untilHeld(held)
        held.releaseListings()
        #expect(await answers.next() == ["documents", "invoices"])
        #expect(await answers.next() == nil)
    }

    @Test func stoppingEndsAQuestionThatWaits() async throws {
        let (finder, held) = try await heldFinder()
        var answers = finder.results(matching: FolderQuery("documents")).makeAsyncIterator()
        #expect(await answers.next() == ["documents"])
        await untilHeld(held)
        await finder.stop()
        #expect(await answers.next() == nil)
        held.releaseListings()
        #expect(await finder.folders(matching: FolderQuery("invoices")).isEmpty)
    }

    /// Waits until the walk reads its first folder: a listing let go before it began would
    /// wait forever.
    private func untilHeld(_ fileSystem: ChangingFileSystem) async {
        while fileSystem.heldListingCount == 0 { await Task.yield() }
    }

    /// A finder whose first listing waits.
    private func heldFinder() async throws -> (FoldersBelow, ChangingFileSystem) {
        let held = ChangingFileSystem()
        let root = try await held.item(at: "documents")
        held.holdNextListing()
        return (FoldersBelow(roots: [root], fileSystem: held, interval: .zero), held)
    }
}

/// The standard fixture, which counts how often a folder is read.
private final class CountingFileSystem: FileSystemProviding {
    private let tree = Fixture.standard
    private let count = Mutex(0)
    private let slowFolders = Mutex<Set<FileItem.ID>>([])
    var reads: Int { count.withLock { $0 } }
    /// The folders that do not read quickly.
    var slow: Set<FileItem.ID> {
        get { slowFolders.withLock { $0 } }
        set { slowFolders.withLock { $0 = newValue } }
    }

    func readsQuickly(_ folder: FileItem.ID) -> Bool { !slow.contains(folder) }

    func contents(of folder: FileItem.ID) async throws -> [FileItem] {
        count.withLock { $0 += 1 }
        return try await tree.contents(of: folder)
    }
    func item(at id: FileItem.ID) async throws -> FileItem { try await tree.item(at: id) }
    func locations() async throws -> [FileItem] { try await tree.locations() }
    func favorites() async throws -> [FileItem] { try await tree.favorites() }
    func availableCapacity(of folder: FileItem.ID) async throws -> Int64? {
        try await tree.availableCapacity(of: folder)
    }
}
