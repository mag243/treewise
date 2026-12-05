import Foundation
import Synchronization
import Testing
import TreewiseCore
import TreewiseFileSystem
import TreewiseTestSupport

/// Keeping what modules found in contents, and never the contents (ADR 0059).
@Suite struct ContentValuesCacheTests {
    private let folder: TempDirectory
    private let found = ContentFindings(
        values: ["sender": .text("Kleine Bakker")],
        candidates: ["sender": [ScoredValue(.text("Kleine Bakker"), score: 0.9)]])

    init() throws {
        folder = try TempDirectory()
    }

    private var store: URL { folder.url("cache/ContentValues.plist") }
    private let clock = TickingClock()

    /// A clock that moves a second each time it is read, so no test waits on real time.
    private final class TickingClock: Sendable {
        private let seconds = Mutex(0.0)

        func now() -> Date {
            Date(
                timeIntervalSince1970: seconds.withLock {
                    $0 += 1
                    return $0
                })
        }
    }

    private func cache(generation: String = "1", maximumEntries: Int = 10) -> ContentValuesCache {
        ContentValuesCache(
            file: store, generation: generation, maximumEntries: maximumEntries,
            now: { [clock] in clock.now() })
    }

    private func file(_ name: String, size: Int64 = 5, modified: Double = 100) throws -> FileItem {
        let url = folder.url(name)
        if !FileManager.default.fileExists(atPath: url.path) {
            try Data("Hello".utf8).write(to: url)
        }
        return FileItem(
            id: FileItem.ID(url.path), name: name, kind: .file,
            parentID: FileItem.ID(folder.path), volume: VolumeID("test"),
            modified: Date(timeIntervalSince1970: modified), size: size, isHidden: false)
    }

    @Test func givesWhatWasKeptForTheSameFileAndModule() async throws {
        let cache = cache()
        let item = try file("a.pdf")
        await cache.keep(found, of: item, module: "m", reading: .init(pages: 1))
        #expect(await cache.findings(of: item, module: "m", reading: .init(pages: 1)) == found)
        #expect(await cache.findings(of: item, module: "other", reading: .init(pages: 1)) == nil)
        #expect(await cache.findings(of: item, module: "m", reading: .init(pages: 2)) == nil)
    }

    @Test func aChangedRecognitionListIsAnotherEntry() async throws {
        let cache = cache()
        let item = try file("a.pdf")
        await cache.keep(found, of: item, module: "m", reading: .init(pages: 1, recognition: "1"))
        let other = ContentReading(pages: 1, recognition: "2")
        #expect(await cache.findings(of: item, module: "m", reading: other) == nil)
    }

    @Test func survivesARenameOfTheFile() async throws {
        let cache = cache()
        await cache.keep(found, of: try file("a.pdf"), module: "m", reading: .init(pages: 1))
        try FileManager.default.moveItem(at: folder.url("a.pdf"), to: folder.url("b.pdf"))
        #expect(
            await cache.findings(of: try file("b.pdf"), module: "m", reading: .init(pages: 1))
                == found)
    }

    @Test(arguments: [(Int64(6), 100.0), (Int64(5), 200.0)])
    func forgetsAFileWhoseContentsChanged(size: Int64, modified: Double) async throws {
        let cache = cache()
        await cache.keep(found, of: try file("a.pdf"), module: "m", reading: .init(pages: 1))
        let changed = try file("a.pdf", size: size, modified: modified)
        #expect(await cache.findings(of: changed, module: "m", reading: .init(pages: 1)) == nil)
    }

    @Test func keepsItsEntriesAcrossStarts() async throws {
        await cache().keep(found, of: try file("a.pdf"), module: "m", reading: .init(pages: 1))
        #expect(
            await cache().findings(of: try file("a.pdf"), module: "m", reading: .init(pages: 1))
                == found)
    }

    @Test func aNewGenerationStartsEmpty() async throws {
        await cache(generation: "1").keep(
            found, of: try file("a.pdf"), module: "m", reading: .init(pages: 1))
        let later = cache(generation: "2")
        #expect(
            await later.findings(of: try file("a.pdf"), module: "m", reading: .init(pages: 1))
                == nil)
    }

    @Test func dropsTheLeastRecentlyUsedBeyondItsLimit() async throws {
        let cache = cache(maximumEntries: 2)
        let first = try file("a.pdf")
        await cache.keep(found, of: first, module: "m", reading: .init(pages: 1))
        await cache.keep(found, of: try file("b.pdf"), module: "m", reading: .init(pages: 1))
        _ = await cache.findings(of: first, module: "m", reading: .init(pages: 1))
        await cache.keep(found, of: try file("c.pdf"), module: "m", reading: .init(pages: 1))
        #expect(await cache.count == 2)
        #expect(await cache.findings(of: first, module: "m", reading: .init(pages: 1)) == found)
        #expect(
            await cache.findings(of: try file("b.pdf"), module: "m", reading: .init(pages: 1))
                == nil)
    }

    @Test func emptyingForgetsEverythingAcrossStarts() async throws {
        let cache = cache()
        await cache.keep(found, of: try file("a.pdf"), module: "m", reading: .init(pages: 1))
        await cache.empty()
        #expect(await cache.isEmpty)
        #expect(await self.cache().isEmpty)
    }

    @Test func countsFilesNotEntries() async throws {
        let cache = cache()
        let item = try file("a.pdf")
        await cache.keep(found, of: item, module: "m", reading: .init(pages: 1))
        await cache.keep(found, of: item, module: "m", reading: .init(pages: 3))
        await cache.keep(found, of: item, module: "other", reading: .init(pages: 1))
        await cache.keep(found, of: try file("b.pdf"), module: "m", reading: .init(pages: 1))
        #expect(await cache.fileCount == 2)
    }

    @Test func keepsValuesNotContents() async throws {
        await cache().keep(found, of: try file("a.pdf"), module: "m", reading: .init(pages: 1))
        let stored = try Data(contentsOf: store)
        #expect(stored.range(of: Data("Hello".utf8)) == nil)
        #expect(stored.range(of: Data("a.pdf".utf8)) == nil)
    }
}
