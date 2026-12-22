import Foundation
import Testing
import TreewiseCore
import TreewiseFileSystem
import TreewiseModuleInterface
import TreewiseTestSupport

@testable import TreewiseUI

/// A proposal whose folder goes, as one removed, renamed or moved, is asked again at once,
/// not after the folder learned from is read again (ADR 0189).
@MainActor
@Suite struct SmartFilingLostPlaceTests {
    private let harness: SmartFilingKeeperHarness
    private let bar: SmartFilingBarModel

    init() async throws {
        harness = try SmartFilingKeeperHarness()
        // The folder is not read again while the test runs: what changes is the asking.
        harness.quietTime = .seconds(3600)
        try harness.root.makeFile("Docs/2025/Salary/a.txt", contents: "Salary")
        try harness.root.makeFile("In/new.txt", contents: "Salary")
        await harness.learnFromDocs()
        bar = SmartFilingBarModel(keeper: harness.keeper) { items, _ in
            SmartFilingNaming(Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0.name) }))
        }
    }

    private var destination: [String]? {
        if case .one(let entry) = bar.shown { entry.destination?.path } else { nil }
    }

    /// Takes the folder Salary away, as the user moving it out of the folder learned from.
    private func loseSalary() throws {
        try FileManager.default.moveItem(
            at: harness.root.url("Docs/2025/Salary"), to: harness.root.url("Salary"))
        harness.changes.report(below: harness.docs.rawValue)
    }

    @Test func aReadyProposalThatLostItsFolderIsAskedAgain() async throws {
        await harness.watchInbox()
        let item = try await harness.item("In/new.txt")
        bar.follow([item])
        await bar.settle()
        #expect(destination == ["2025", "Salary"])
        let asked = harness.host.smartFiling.questions.count
        try loseSalary()
        await harness.wait { harness.keeper.proposals[item.id] == nil }
        #expect(harness.keeper.proposals[item.id] == nil)
        #expect(harness.host.smartFiling.questions.count > asked)
    }

    @Test func anAnswerThatLostItsFolderIsAskedAgain() async throws {
        bar.ask(about: [try await harness.item("In/new.txt")])
        await bar.settle()
        #expect(destination == ["2025", "Salary"])
        try loseSalary()
        await harness.wait { harness.keeper.answers.values.allSatisfy(\.destinations.isEmpty) }
        bar.follow([try await harness.item("In/new.txt")])
        await bar.settle()
        #expect(destination == nil)
        #expect(bar.shown != nil, "The bar still speaks of the file the user asked about")
    }

    /// Only what a bar shows is asked again: the files selected before are let go.
    @Test func anAnswerGoesWhenItsFileIsNoLongerSelected() async throws {
        let item = try await harness.item("In/new.txt")
        bar.ask(about: [item])
        await bar.settle()
        #expect(harness.keeper.answers[item.id] != nil)
        bar.follow([])
        #expect(harness.keeper.answers[item.id] == nil)
    }

    @Test func aChangeThatTakesNoFolderAsksNothing() async throws {
        bar.ask(about: [try await harness.item("In/new.txt")])
        await bar.settle()
        let asked = harness.host.smartFiling.questions.count
        try harness.root.makeFile("Docs/2025/Salary/b.txt", contents: "Salary")
        harness.changes.report(below: harness.docs.rawValue)
        #expect(await eventuallyOnDisk { harness.keeper.placeChecks > 0 })
        await harness.keeper.settle()
        #expect(harness.host.smartFiling.questions.count == asked)
        #expect(destination == ["2025", "Salary"])
    }

    /// Read again, a folder renamed below it is known by its new name, so what the user was
    /// told is asked again too.
    @Test func anAnswerIsAskedAgainOnceItsFolderIsReadAgain() async throws {
        let quick = try SmartFilingKeeperHarness()
        try quick.root.makeFile("Docs/2025/Salary/a.txt", contents: "Salary")
        try quick.root.makeFile("In/new.txt", contents: "Salary")
        await quick.learnFromDocs()
        _ = try await quick.keeper.proposal(for: try await quick.item("In/new.txt"))
        let asked = quick.host.smartFiling.questions.count
        quick.changes.report(below: quick.docs.rawValue)
        #expect(await eventuallyOnDisk { quick.host.smartFiling.questions.count > asked })
    }
}
