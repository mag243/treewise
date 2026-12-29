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
        await finder.prepare()
        let reads = fileSystem.reads
        #expect(reads > 1)
        _ = await finder.folders(matching: FolderQuery("manuals"))
        #expect(fileSystem.reads == reads)
    }

    @Test func aLocationInsideAnotherGivesItsFoldersOnce() async throws {
        let finder = try await finder(["documents", "invoices"])
        #expect(await finder.folders(matching: FolderQuery("invoices")) == ["invoices"])
    }
}

/// The standard fixture, which counts how often a folder is read.
private final class CountingFileSystem: FileSystemProviding {
    private let tree = Fixture.standard
    private let count = Mutex(0)
    var reads: Int { count.withLock { $0 } }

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
