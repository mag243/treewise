import Foundation
import Synchronization
import Testing
import TreewiseTestSupport

@testable import TreewiseCore

/// Keeps a list in memory.
actor MemoryKeeper: CatalogKeeping {
    private var record: CatalogRecord?
    func read() -> CatalogRecord? { record }
    func write(_ record: CatalogRecord) { self.record = record }
}

/// The standard fixture as a disk that is slow: it can hold its readings, fail them and move
/// the time on.
final class SlowDisk: Sendable {
    private struct State {
        var reads: [FileItem.ID] = []
        var underWay = 0
        var mostAtOnce = 0
        var isHeld = false
        var failure: FileSystemError?
        var heldFolders: Set<FileItem.ID> = []
        var heldAfter: Set<FileItem.ID> = []
        var failing: Set<FileItem.ID> = []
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
    func hold(_ ids: Set<FileItem.ID>) { state.withLock { $0.heldFolders = ids } }
    func holdAfter(_ ids: Set<FileItem.ID>) { state.withLock { $0.heldAfter = ids } }
    func fail(_ ids: Set<FileItem.ID>) { state.withLock { $0.failing = ids } }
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
        while state.withLock({ $0.heldFolders.contains(folder) }) { await Task.yield() }
        if let failure { throw failure }
        if state.withLock({ $0.failing.contains(folder) }) {
            throw FileSystemError.notReadable(folder)
        }
        let items = try await tree.contents(of: folder)
        while state.withLock({ $0.heldAfter.contains(folder) }) { await Task.yield() }
        return items
    }
}

/// A list of the fixture's Documents, and questions to it by name.
protocol CatalogTesting {
    var disk: SlowDisk { get }
}

extension CatalogTesting {
    func catalog(
        most: Int = FolderCatalog.mostItems, keeper: (any CatalogKeeping)? = nil
    ) -> FolderCatalog {
        FolderCatalog(
            root: "documents", interval: .zero, most: most, now: { [disk] in disk.now },
            keeper: keeper, read: { [disk] in try await disk.read($0) })
    }

    func names(
        _ text: String, in catalog: FolderCatalog, below folder: FileItem.ID = "documents"
    ) async -> Set<String> {
        var last = SubfolderSearch.Found()
        for await found in results(text, in: catalog, below: folder) { last = found }
        #expect(last.isWhole)
        return Set(last.items.map(\.name))
    }

    func results(
        _ text: String, in catalog: FolderCatalog, below folder: FileItem.ID = "documents"
    ) -> AsyncStream<SubfolderSearch.Found> {
        catalog.results(below: folder, includesHidden: false) {
            $0.name.localizedCaseInsensitiveContains(text)
        }
    }

    var invoices: Set<String> { ["Invoice 2026-08.pdf", "Invoice 2026-09.pdf"] }
}
