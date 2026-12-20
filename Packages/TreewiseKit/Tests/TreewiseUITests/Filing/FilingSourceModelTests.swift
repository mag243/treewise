import Foundation
import Testing
import TreewiseCore
import TreewiseFileSystem
import TreewiseModuleInterface

@testable import TreewiseUI

/// The sheet with the folders below one the user points at, and the report (ADR 0186).
@MainActor
@Suite struct FilingSourceModelTests {
    let harness: FilingKeeperHarness

    init() throws {
        harness = try FilingKeeperHarness()
        try harness.root.makeFile("Docs/2025/Salary/a.txt", contents: "Salary")
        try harness.root.makeFile("Docs/2025/Salary/b.txt", contents: "Salary")
        try harness.root.makeFile("Docs/2025/Tax/c.txt", contents: "Tax")
    }

    private func loaded(_ source: FilingSource = FilingSource()) async -> FilingSourceModel {
        await harness.keeper.refresh()
        let model = FilingSourceModel(folder: harness.docs, source: source, isNew: true)
        await model.load(from: harness.keeper)
        return model
    }

    @Test func showsOneLineForAFolderOfEveryYear() async {
        let model = await loaded()
        #expect(
            model.selection?.lines.map(\.folder) == [["{year}", "Salary"], ["{year}", "Tax"]])
        #expect(model.documents == 3)
    }

    @Test func untickingAFolderReadsFewerDocuments() async {
        let model = await loaded()
        model.setReads(["{year}", "Salary"], false)
        #expect(model.documents == 1)
        #expect(model.source.leftOut == [["{year}", "Salary"]])
    }

    @Test func nothingTickedCannotBeLearnedFrom() async {
        let model = await loaded()
        model.leftOutNames = "Sal*, tax ,"
        #expect(model.source.leftOutNames == ["Sal*", "tax"])
        #expect(!model.canLearn)
    }

    @Test func aFolderThatCannotBeReadSaysSo() async {
        await harness.keeper.refresh()
        let model = FilingSourceModel(
            folder: FileItem.ID(harness.root.url("Gone").path), source: FilingSource(),
            isNew: true)
        await model.load(from: harness.keeper)
        #expect(model.isUnreadable)
    }

    @Test func countsTheDocumentsInAFolderToWatch() async throws {
        try harness.root.makeFile("In/a.txt", contents: "Tax")
        try harness.root.makeFile("In/b.zip", contents: "")
        await harness.keeper.refresh()
        #expect(await harness.keeper.documentsThere(in: harness.inbox) == 1)
    }

    private func learned(_ change: (inout FilingSource) -> Void) -> FilingKeeper.Learned {
        var source = FilingSource(device: "Laptop")
        change(&source)
        var learned = FilingKeeper.Learned(
            folder: FilingFolder(id: "1", path: "/Users/me/Docs", source: source))
        learned.status = .ready
        var knowledge = FilingKnowledge(addOn: FilingAddOn(id: "filing", version: 1))
        knowledge.report = FilingReport(
            folders: [
                .init(folders: ["A"], documents: 9, asked: 9, right: 8, sureness: .ofOne),
                .init(folders: ["B"], documents: 1, asked: 0, right: 0, sureness: .ofNone),
            ], mixups: [.init(folders: ["A"], takenFor: ["B"], documents: 1)], copies: [])
        learned.knowledge = knowledge
        return learned
    }

    @Test func theReportCountsDownToWholeDocuments() {
        let text = FilingReportText.summary(of: learned { _ in })
        #expect(text.contains("In 1 of 2 folders"))
        #expect(text.contains("88 in 100"))
    }

    /// Only a folder left out for its copies can be included from the report.
    @Test func theReportOffersCopiesLeftOut() {
        let remarks = FilingReportText.remarks(
            of: learned {
                $0.found(copies: [["Accountant"]])
                $0.setReads(["Private"], false)
            })
        #expect(remarks.compactMap(\.copies) == [["Accountant"]])
        #expect(remarks.count == 3)
    }

    @Test func aFolderOfAnotherDeviceNamesIt() {
        let folder = learned { _ in }
        #expect(FilingReportText.line(of: folder, on: "Studio").hasSuffix("pointed at on Laptop"))
        #expect(!FilingReportText.line(of: folder, on: "Laptop").contains("Laptop"))
    }
}
