import Foundation
import Observation
import Testing
import TreewiseCore
import TreewiseTestSupport

@testable import TreewiseFileSystem
@testable import TreewiseUI

/// A folder taken off the list while it is read is read no further, and nothing of it stays
/// (ADR 0187).
@MainActor
@Suite struct SmartFilingForgetTests {
    private static let documents = SmartFilingLearner.documentsInLesson + 10
    private let harness: SmartFilingKeeperHarness
    private var keeper: SmartFilingKeeper { harness.keeper }

    init() async throws {
        harness = try SmartFilingKeeperHarness()
        for number in 0..<Self.documents {
            try harness.root.makeFile("Docs/2025/Salary/\(number).txt", contents: "Salary")
        }
        await harness.gate.close()
        await keeper.refresh()
        await keeper.learn(from: harness.docs, keeper.newSource)
        await harness.gate.untilHolding()
    }

    private func forgetWhileItIsRead() async throws -> String {
        let id = try #require(keeper.learned.first?.id)
        await keeper.forget(id)
        await harness.gate.open()
        await keeper.settle()
        return id
    }

    @Test func readingStops() async throws {
        let id = try await forgetWhileItIsRead()
        #expect(harness.host.smartFiling.requests.count <= ContentExtractor.documentsAtOnce)
        #expect(harness.host.smartFiling.lessons.isEmpty)
        #expect(await harness.store.kept(ofFolder: id) == 0)
    }

    @Test func aFolderThatWaitsIsReadAfterIt() async throws {
        try harness.root.makeFolder("Other")
        try harness.root.makeFile("Other/a.txt", contents: "Salary")
        let other = FileItem.ID(harness.root.url("Other").path)
        await keeper.learn(from: other, keeper.newSource)
        _ = try await forgetWhileItIsRead()
        #expect(keeper.learned.map(\.folder.path) == [other.rawValue])
        #expect(keeper.learned.first?.status == .ready)
    }

    /// The moment what was learned is shown is also the moment its size is asked for.
    @Test func turningSmartFilingOffAsAFolderIsReadyShowsNothing() async throws {
        stopWhenReady()
        await harness.gate.open()
        #expect(await eventuallyOnDisk { keeper.learned.isEmpty })
        await keeper.settle()
        #expect(keeper.learned.isEmpty)
    }

    /// Stops the keeper as soon as a change shows the folder as ready.
    private func stopWhenReady() {
        let keeper = keeper
        guard keeper.learned.first?.status != .ready else { return keeper.stop() }
        withObservationTracking {
            _ = keeper.learned
        } onChange: {
            Task { @MainActor in stopWhenReady() }
        }
    }

    @Test func turningSmartFilingOffKeepsWhatWasLearned() async throws {
        await harness.gate.open()
        await keeper.settle()
        let id = try #require(keeper.learned.first?.id)
        harness.isOn = false
        await keeper.refresh()
        #expect(await harness.store.kept(ofFolder: id) > 0)
    }
}
