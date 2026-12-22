import Foundation
import Testing
import TreewiseCore
import TreewiseFileSystem
import TreewiseModuleInterface
import TreewiseTestSupport

@testable import TreewiseUI

/// Learning goes on in the background at a low priority; a question the user waits for is
/// asked at a high one (ADR 0189).
@MainActor
@Suite struct SmartFilingPriorityTests {
    private let harness: SmartFilingKeeperHarness

    init() throws {
        harness = try SmartFilingKeeperHarness()
        try harness.root.makeFile("Docs/2025/Salary/a.txt", contents: "Salary")
        try harness.root.makeFile("In/new.txt", contents: "Salary")
    }

    /// Waited for by looking, not by awaiting the task, which would raise its priority.
    @Test func learningReadsAtALowPriority() async {
        let keeper = harness.keeper
        await keeper.refresh()
        await keeper.learn(from: harness.docs, keeper.newSource)
        _ = await eventuallyOnDisk { keeper.learned.first?.status == .ready }
        let priorities = harness.readPriorities.all + harness.host.smartFiling.priorities
        #expect(!harness.host.smartFiling.lessons.isEmpty)
        #expect(priorities.allSatisfy { $0 == .utility }, "\(priorities)")
    }

    @Test func aFileAskedAboutIsReadAtAHighPriority() async throws {
        await harness.learnFromDocs()
        harness.readPriorities.clear()
        harness.host.smartFiling.clearPriorities()
        let bar = SmartFilingBarModel(keeper: harness.keeper) { items, _ in
            SmartFilingNaming(Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0.name) }))
        }
        bar.ask(about: [try await harness.item("In/new.txt")])
        await bar.settle()
        #expect(harness.readPriorities.all == [.userInitiated])
        #expect(!harness.host.smartFiling.questions.isEmpty)
        #expect(harness.host.smartFiling.priorities.allSatisfy { $0 == .userInitiated })
    }

    @Test func aFileInAWatchedFolderIsReadAtAHighPriority() async {
        await harness.learnFromDocs()
        harness.readPriorities.clear()
        harness.host.smartFiling.clearPriorities()
        await harness.watchInbox()
        let priorities = harness.readPriorities.all + harness.host.smartFiling.priorities
        #expect(!priorities.isEmpty)
        #expect(priorities.allSatisfy { $0 == .userInitiated })
    }
}
