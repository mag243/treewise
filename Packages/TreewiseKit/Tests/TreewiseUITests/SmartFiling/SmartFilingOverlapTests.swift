import Foundation
import Testing
import TreewiseCore
import TreewiseFileSystem
import TreewiseModuleInterface
import TreewiseTestSupport

@testable import TreewiseUI

/// A folder inside one Treewise learns from is refused, and one above it replaces it, so
/// nothing counts twice (ADR 0187).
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
            SmartFilingOverlapText.message(harness.keeper.learned[0].folder).detail
                == "It is part of “Docs”.")
    }

    @Test func aFolderAboveOneLearnedFromOffersToReplaceIt() async {
        await harness.keeper.refresh()
        await harness.keeper.learn(from: id("Docs/2025"), harness.keeper.newSource)
        await harness.keeper.settle()
        let overlap = harness.keeper.overlap(of: harness.docs)
        #expect(overlap == .above([harness.keeper.learned[0].folder]))
        #expect(
            SmartFilingOverlapText.question(
                harness.keeper.learned.map(\.folder), folder: harness.docs)
                == .init(
                    title: "Learn from “Docs” instead?",
                    detail: "It contains “2025”, which Treewise already learns from."))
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
        #expect(
            SmartFilingOverlapText.question(
                harness.keeper.learned.map(\.folder), folder: harness.docs
            ).detail == "It contains 2 folders Treewise already learns from.")
    }
}
