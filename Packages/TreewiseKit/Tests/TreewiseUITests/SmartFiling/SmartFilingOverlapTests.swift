import Foundation
import Testing
import TreewiseCore
import TreewiseFileSystem
import TreewiseModuleInterface
import TreewiseTestSupport

@testable import TreewiseUI

/// A folder inside one Treewise learns from is refused, and one above it replaces it, so
/// nothing counts twice (owner, 2026-12-21).
@MainActor
@Suite struct SmartFilingOverlapTests {
    private let harness: SmartFilingKeeperHarness

    init() async throws {
        harness = try SmartFilingKeeperHarness()
        try harness.root.makeFile("Docs/2025/Salary/a.txt", contents: "Salary")
        try harness.root.makeFolder("Docs 2")
    }

    private func id(_ path: String) -> FileItem.ID { FileItem.ID(harness.root.url(path).path) }

    @Test func aFolderInsideOneLearnedFromIsRefused() async {
        await harness.learnFromDocs()
        let overlap = harness.keeper.overlap(of: id("Docs/2025/Salary"))
        #expect(overlap == .inside(harness.keeper.learned[0].folder))
        #expect(
            overlap.map(SmartFilingOverlapText.message)
                == "Treewise already learns from it, through “Docs”.")
    }

    @Test func aFolderAboveOneLearnedFromOffersToReplaceIt() async {
        await harness.keeper.refresh()
        await harness.keeper.learn(from: id("Docs/2025"), harness.keeper.newSource)
        await harness.keeper.settle()
        let overlap = harness.keeper.overlap(of: harness.docs)
        #expect(overlap == .above([harness.keeper.learned[0].folder]))
        #expect(
            overlap.map { SmartFilingOverlapText.question($0, folder: harness.docs) }
                == "“Docs” holds “2025”, which Treewise learns from. Replace it with “Docs”?")
    }

    @Test func aFolderBesideOneLearnedFromIsNoOverlap() async {
        await harness.learnFromDocs()
        #expect(harness.keeper.overlap(of: id("Docs 2")) == nil)
        #expect(harness.keeper.overlap(of: harness.docs) == nil, "The same one is changed")
    }

    @Test func replacingLeavesOnlyTheLargerFolder() async {
        await harness.keeper.refresh()
        await harness.keeper.learn(from: id("Docs/2025"), harness.keeper.newSource)
        await harness.keeper.settle()
        let inner = harness.keeper.learned.map(\.id)
        await harness.keeper.learn(
            from: harness.docs, harness.keeper.newSource, replacing: inner)
        await harness.keeper.settle()
        #expect(harness.keeper.learned.map(\.folder.path) == [harness.docs.rawValue])
        for id in inner { #expect(await harness.store.kept(ofFolder: id) == 0) }
    }

    @Test func aFolderAboveSeveralNamesHowMany() async {
        await harness.keeper.refresh()
        for path in ["Docs/2025/Salary", "Docs/2025/Tax"] {
            await harness.keeper.learn(from: id(path), harness.keeper.newSource)
        }
        await harness.keeper.settle()
        let overlap = harness.keeper.overlap(of: harness.docs)
        #expect(
            overlap.map { SmartFilingOverlapText.question($0, folder: harness.docs) }
                == "“Docs” holds 2 folders Treewise learns from. Replace them with “Docs”?")
    }
}
