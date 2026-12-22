import Foundation
import Testing
import TreewiseCore
import TreewiseFileSystem
import TreewiseModuleInterface
import TreewiseTestSupport

@testable import TreewiseUI

/// The limit on what Smart Filing keeps, and what is kept of each folder (ADR 0192).
@MainActor
@Suite struct SmartFilingKeeperLimitTests {
    private let harness: SmartFilingKeeperHarness
    private var keeper: SmartFilingKeeper { harness.keeper }
    private var addOn: SmartFilingAddOn {
        SmartFilingAddOn(id: SmartFilingKeeperHarness.addOnID, version: 1)
    }

    init() throws {
        harness = try SmartFilingKeeperHarness()
        try harness.root.makeFile("Docs/2025/Salary/a.txt", contents: "Salary")
    }

    @Test func tellsWhatIsKeptOfEachFolderAndInAll() async throws {
        await harness.learnFromDocs()
        let learned = try #require(keeper.learned.first)
        #expect(learned.kept > 0)
        #expect(keeper.keptInAll == learned.kept)
        #expect(keeper.limit == SmartFilingStore.usualLimit)
    }

    /// A folder that would pass the limit is not kept, and says why.
    @Test func aFolderPastTheLimitIsNotKept() async throws {
        await harness.store.setLimit(1)
        await harness.learnFromDocs()
        let learned = try #require(keeper.learned.first)
        #expect(learned.status == .failed(.tooMuch))
        #expect(learned.kept == 0)
        let id = learned.id
        #expect(await harness.store.knowledge(ofFolder: id, by: addOn) == nil)
    }

    /// An answer larger than one may be is as a folder past the limit.
    @Test func anAnswerTooLargeIsAsPastTheLimit() async throws {
        harness.host.smartFiling.setLessonError(.tooLarge)
        await harness.learnFromDocs()
        #expect(keeper.learned.first?.status == .failed(.tooMuch))
    }

    /// A larger limit reads the folders that did not fit.
    @Test func aLargerLimitReadsWhatDidNotFit() async throws {
        await harness.store.setLimit(1)
        await harness.learnFromDocs()
        await keeper.setLimit(SmartFilingStore.usualLimit)
        await keeper.settle()
        #expect(keeper.learned.first?.status == .ready)
        #expect(keeper.limit == SmartFilingStore.usualLimit)
    }

    /// A limit chosen below what is kept removes nothing, also when a folder is read again
    /// (ADR 0192).
    @Test func aLowerLimitKeepsWhatWasLearnedWhenTheFolderIsReadAgain() async throws {
        try harness.root.makeFile("Docs/2025/Salary/a.txt", contents: "Salary")
        await harness.learnFromDocs()
        let kept = harness.keeper.learned[0].kept
        #expect(kept > 0)
        await harness.keeper.setLimit(1)
        try harness.root.makeFile("Docs/2025/Tax/b.txt", contents: "Tax")
        let lessons = harness.host.smartFiling.lessons.count
        harness.changes.report(below: harness.docs.rawValue)
        await harness.wait { harness.host.smartFiling.lessons.count > lessons }
        #expect(harness.keeper.learned[0].knowledge != nil)
        #expect(harness.keeper.learned[0].kept >= kept)
        #expect(await harness.store.kept(ofFolder: harness.keeper.learned[0].id) >= kept)
    }
}
