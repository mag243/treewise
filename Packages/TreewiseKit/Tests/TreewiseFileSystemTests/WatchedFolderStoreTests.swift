import Foundation
import Testing
import TreewiseCore
import TreewiseFileSystem
import TreewiseTestSupport

/// The folders of this Mac Treewise watches (ADR 0186).
@Suite struct WatchedFolderStoreTests {
    private let root: TempDirectory
    private let store: WatchedFolderStore
    private static let since = Date(timeIntervalSince1970: 1000)

    init() throws {
        root = try TempDirectory()
        store = WatchedFolderStore(directory: root.url("private"))
    }

    @Test func keepsAWatchedFolderOverARestart() async throws {
        var folder = WatchedFolder(path: try root.makeFolder("In").path, since: Self.since)
        folder.proposesOneOfThree = false
        folder.dismissed = [.init(volume: "disk", file: 4)]
        await store.keep(folder)
        let read = await WatchedFolderStore(directory: root.url("private")).all()
        #expect(read.map(\.id) == [folder.id])
        #expect(read.first?.proposesOneOfThree == false)
        #expect(read.first?.dismissed == folder.dismissed)
    }

    @Test func followsAFolderThatWasRenamed() async throws {
        let path = try root.makeFolder("In").path
        await store.keep(WatchedFolder(path: path, since: Self.since))
        try FileManager.default.moveItem(atPath: path, toPath: root.url("Inbox").path)
        let found = try #require(await store.all().first?.path)
        #expect((found as NSString).lastPathComponent == "Inbox")
    }

    @Test func aFolderThatIsGoneStaysListed() async throws {
        let path = root.url("never").path
        await store.keep(WatchedFolder(path: path, since: Self.since))
        #expect(await store.all().map(\.path) == [path])
    }

    @Test func aFolderIsWatchedOnce() async throws {
        let path = try root.makeFolder("In").path
        await store.keep(WatchedFolder(path: path, since: Self.since))
        let again = WatchedFolder(path: path, since: Self.since)
        await store.keep(again)
        #expect(await store.all().map(\.id) == [again.id])
        await store.remove(again.id)
        #expect(await store.all().isEmpty)
    }
}
