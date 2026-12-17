import Foundation
import Testing
import TreewiseFileSystem
import TreewiseTestSupport

/// The folders the user added on iOS, kept as bookmarks between launches (ADR 0045).
@Suite struct AddedFoldersTests {
    private func folders(in directory: TempDirectory) -> AddedFolders {
        AddedFolders(
            store: BookmarkStore(
                storage: FileBookmarkStorage(file: directory.url("Support/locations.json"))))
    }

    /// The real paths of folders, as a resolved bookmark may name the
    /// temporary directory through `/private`.
    private func paths(_ folders: [URL]) -> [String] {
        folders.map { $0.resolvingSymlinksInPath().path }
    }

    @Test func anAddedFolderIsListed() async throws {
        let directory = try TempDirectory()
        let photos = try directory.makeFolder("Photos")
        let added = folders(in: directory)

        try await added.add(photos)

        #expect(paths(await added.folders()) == paths([photos]))
    }

    @Test func addedFoldersAreFoundAgainAfterARelaunch() async throws {
        let directory = try TempDirectory()
        let photos = try directory.makeFolder("Photos")
        let work = try directory.makeFolder("Work")
        try await folders(in: directory).add(photos)
        try await folders(in: directory).add(work)

        let relaunched = folders(in: directory)
        await relaunched.load()

        #expect(paths(await relaunched.folders()) == paths([photos, work]))
    }

    @Test func aFolderAddedTwiceIsListedOnce() async throws {
        let directory = try TempDirectory()
        let photos = try directory.makeFolder("Photos")
        let added = folders(in: directory)

        try await added.add(photos)
        try await added.add(photos)

        #expect(await added.folders().count == 1)
    }

    @Test func aRemovedFolderLeaves() async throws {
        let directory = try TempDirectory()
        let photos = try directory.makeFolder("Photos")
        let work = try directory.makeFolder("Work")
        let added = folders(in: directory)
        try await added.add(photos)
        try await added.add(work)

        await added.remove(photos)

        #expect(paths(await added.folders()) == paths([work]))
        let relaunched = folders(in: directory)
        await relaunched.load()
        #expect(paths(await relaunched.folders()) == paths([work]))
    }

    @Test func aFolderThatNoLongerResolvesIsLeftOut() async throws {
        let directory = try TempDirectory()
        let photos = try directory.makeFolder("Photos")
        let work = try directory.makeFolder("Work")
        try await folders(in: directory).add(photos)
        try await folders(in: directory).add(work)
        try FileManager.default.removeItem(at: photos)

        let relaunched = folders(in: directory)
        await relaunched.load()

        #expect(paths(await relaunched.folders()) == paths([work]))
    }

    /// A stale bookmark whose data cannot be made again, as iOS refuses outside the folder's
    /// scope, keeps its folder (audit 2026-11, A18).
    @Test func aStaleBookmarkThatCannotBeRenewedKeepsItsFolder() async throws {
        let directory = try TempDirectory()
        let photos = try directory.makeFolder("Photos")
        let storage = InMemoryBookmarkStorage()
        try await AddedFolders(
            store: BookmarkStore(storage: storage, resolver: BookmarkStoreTests.FakeResolver())
        ).add(photos)

        let relaunched = AddedFolders(
            store: BookmarkStore(
                storage: storage,
                resolver: BookmarkStoreTests.FakeResolver(stale: true, cannotRenew: true)))
        await relaunched.load()

        #expect(paths(await relaunched.folders()) == paths([photos]))
    }

    /// A folder that is gone, or on a drive not attached, is kept and named, so the sidebar
    /// can offer to connect it again (ADR 0111).
    @Test func aFolderThatIsGoneIsListedAsUnavailableByName() async throws {
        let directory = try TempDirectory()
        let photos = try directory.makeFolder("Photos")
        try await folders(in: directory).add(photos)
        try FileManager.default.removeItem(at: photos)

        let relaunched = folders(in: directory)
        await relaunched.load()

        #expect(await relaunched.unavailable().map(\.name) == ["Photos"])
    }

    @Test func reconnectingPutsThePickedFolderInPlaceOfTheUnavailableOne() async throws {
        let directory = try TempDirectory()
        let photos = try directory.makeFolder("Photos")
        try await folders(in: directory).add(photos)
        try FileManager.default.removeItem(at: photos)
        let relaunched = folders(in: directory)
        await relaunched.load()
        let gone = try #require(await relaunched.unavailable().first)
        let found = try directory.makeFolder("Photos Again")

        try await relaunched.reconnect(gone, to: found)

        #expect(paths(await relaunched.folders()) == paths([found]))
        #expect(await relaunched.unavailable().isEmpty)
        let again = folders(in: directory)
        await again.load()
        #expect(paths(await again.folders()) == paths([found]), "only the new one is kept")
    }

    @Test func aForgottenUnavailableFolderStaysGone() async throws {
        let directory = try TempDirectory()
        let photos = try directory.makeFolder("Photos")
        try await folders(in: directory).add(photos)
        try FileManager.default.removeItem(at: photos)
        let relaunched = folders(in: directory)
        await relaunched.load()
        let gone = try #require(await relaunched.unavailable().first)

        await relaunched.forget(gone)

        #expect(await relaunched.unavailable().isEmpty)
        let again = folders(in: directory)
        await again.load()
        #expect(await again.unavailable().isEmpty)
    }

    @Test func storageWithoutAFileHoldsNoBookmarks() throws {
        let directory = try TempDirectory()
        #expect(FileBookmarkStorage(file: directory.url("missing.json")).load().isEmpty)
    }

    /// Resolves a bookmark only to the very folder it was made for: one made anew at the
    /// same place is another, the hardest the system may be on a folder that was deleted.
    private struct SameFolderResolver: BookmarkResolving {
        struct Gone: Error {}

        private static func number(of path: String) -> String? {
            let attributes = try? FileManager.default.attributesOfItem(atPath: path)
            return (attributes?[.systemFileNumber] as? NSNumber)?.stringValue
        }

        func bookmarkData(for url: URL) throws -> Data {
            guard let number = Self.number(of: url.path) else { throw Gone() }
            return Data("\(number)\n\(url.path)".utf8)
        }

        func resolve(_ data: Data) throws -> (url: URL, isStale: Bool) {
            let parts = (String(bytes: data, encoding: .utf8) ?? "").split(
                separator: "\n", maxSplits: 1)
            guard parts.count == 2, Self.number(of: String(parts[1])) == String(parts[0]) else {
                throw Gone()
            }
            return (URL(fileURLWithPath: String(parts[1])), false)
        }
    }

    /// A folder deleted and made anew at its place, as the sample files' (ADR 0178), takes
    /// the place of the bookmark that cannot find it: never a second location beside it.
    @Test func aFolderMadeAnewTakesThePlaceOfItsBookmarkOutOfReach() async throws {
        let directory = try TempDirectory()
        let storage = InMemoryBookmarkStorage()
        let samples = try directory.makeFolder("Samples")
        let first = AddedFolders(
            store: BookmarkStore(storage: storage, resolver: SameFolderResolver()))
        let id = try await first.add(samples, inPlaceOf: nil)
        try FileManager.default.removeItem(at: samples)
        try directory.makeFolder("Samples")

        let store = BookmarkStore(storage: storage, resolver: SameFolderResolver())
        let relaunched = AddedFolders(store: store)
        await relaunched.load()
        #expect(await relaunched.folders().isEmpty)
        #expect(await relaunched.unavailable().map(\.id) == [id])

        let again = try await relaunched.add(samples, inPlaceOf: id)

        #expect(paths(await relaunched.folders()) == paths([samples]))
        #expect(await relaunched.unavailable().isEmpty)
        #expect(await store.bookmarks().map(\.id) == [again])
    }

    /// Without a bookmark out of reach to take the place of, the folder is added as any.
    @Test func aFolderInPlaceOfABookmarkThatIsNotOutOfReachIsAdded() async throws {
        let directory = try TempDirectory()
        let photos = try directory.makeFolder("Photos")
        let added = folders(in: directory)

        let id = try await added.add(photos, inPlaceOf: UUID())
        let same = try await added.add(photos, inPlaceOf: id)

        #expect(paths(await added.folders()) == paths([photos]))
        #expect(id == same)
    }
}
