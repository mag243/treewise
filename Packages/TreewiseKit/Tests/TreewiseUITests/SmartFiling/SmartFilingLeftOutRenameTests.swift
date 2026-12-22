import Foundation
import Testing
import TreewiseCore
import TreewiseFileSystem
import TreewiseModuleInterface
import TreewiseTestSupport

@testable import TreewiseUI

/// A folder left out stays left out when it is renamed (ADR 0189).
@MainActor
@Suite struct SmartFilingLeftOutRenameTests {
    private let harness: SmartFilingKeeperHarness

    init() throws {
        harness = try SmartFilingKeeperHarness()
        try harness.root.makeFile("Docs/2025/Salary/a.txt", contents: "Salary")
        try harness.root.makeFile("Docs/2025/Tax/b.txt", contents: "Tax")
    }

    @Test func aFolderLeftOutAndRenamedStaysLeftOut() async throws {
        let keeper = harness.keeper
        await keeper.refresh()
        var source = keeper.newSource
        source.setReads([SmartFilingYear.mark, "Tax"], false)
        await keeper.learn(from: harness.docs, source)
        await keeper.settle()
        try FileManager.default.moveItem(
            at: harness.root.url("Docs/2025/Tax"), to: harness.root.url("Docs/2025/Taxes"))
        let lessons = harness.host.smartFiling.lessons.count
        harness.changes.report(below: harness.docs.rawValue)
        await harness.wait {
            keeper.learned.first?.folder.source.leftOut == [[SmartFilingYear.mark, "Taxes"]]
        }
        #expect(keeper.learned.first?.folder.source.leftOut == [[SmartFilingYear.mark, "Taxes"]])
        let read = harness.host.smartFiling.lessons.dropFirst(lessons).flatMap(\.added)
        #expect(!read.contains { $0.folders.contains("Taxes") }, "Its documents are not read")
    }
}
