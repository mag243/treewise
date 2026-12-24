import Foundation
import Testing
import TreewiseCore
import TreewiseTestSupport

@testable import TreewiseUI

/// What the details pane says Smart Filing does with a folder (ADR 0188).
@MainActor
@Suite struct SmartFilingRoleTests {
    private let harness: SmartFilingKeeperHarness

    init() async throws {
        harness = try SmartFilingKeeperHarness()
        try harness.root.makeFile("Docs/2025/Salary/a.txt", contents: "Salary")
    }

    private func id(_ path: String) -> FileItem.ID { FileItem.ID(harness.root.url(path).path) }

    private func lines(_ path: String) -> [String] {
        SmartFilingRoleText.lines(harness.keeper.role(of: id(path)))
    }

    private func learn(_ change: (inout SmartFilingSource) -> Void) async {
        await harness.keeper.refresh()
        var source = harness.keeper.newSource
        change(&source)
        await harness.keeper.learn(from: harness.docs, source)
        await harness.keeper.settle()
    }

    @Test func aWatchedFolderSaysSo() async {
        await harness.keeper.refresh()
        await harness.watchInbox()
        #expect(lines("In") == ["Treewise watches this folder"])
    }

    @Test func aFolderPointedAtIsLearnedFrom() async {
        await harness.learnFromDocs()
        #expect(lines("Docs") == ["Treewise learns from this folder"])
    }

    @Test func aFolderBelowTheOnePointedAtSaysTheSame() async {
        await harness.learnFromDocs()
        #expect(lines("Docs/2025/Salary") == ["Treewise learns from this folder"])
    }

    @Test func aFolderLeftOutSaysSoWithThoseInIt() async throws {
        try harness.root.makeFolder("Docs/2025/Tax/Old")
        await learn { $0.leftOut = [["{year}", "Tax"]] }
        #expect(lines("Docs/2025/Tax") == ["Treewise does not learn from this folder"])
        #expect(lines("Docs/2025/Tax/Old") == ["Treewise does not learn from this folder"])
    }

    @Test func copiesLeftOutSayWhy() async {
        await learn { $0.found(copies: [["{year}", "Tax"]]) }
        #expect(
            lines("Docs/2025/Tax") == [
                "Treewise does not learn from this folder: its documents look like copies"
            ])
    }

    @Test func aYearTooOldToBeReadIsNotSaidToBeLearnedFrom() async throws {
        try harness.root.makeFolder("Docs/2010/Salary")
        await harness.learnFromDocs()
        #expect(lines("Docs/2010/Salary").isEmpty)
    }

    @Test func aFolderFilingHasNothingToDoWithSaysNothing() async {
        await harness.learnFromDocs()
        #expect(lines("private").isEmpty)
    }

    @Test func nothingIsSaidWhileFilingIsOff() async {
        await harness.learnFromDocs()
        harness.isOn = false
        await harness.keeper.refresh()
        #expect(lines("Docs").isEmpty)
    }
}
