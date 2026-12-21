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
        harness.host.filing.setLessonError(.tooLarge)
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
}
