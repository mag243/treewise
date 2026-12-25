import Foundation
import Testing
import TreewiseCore
import TreewiseFileSystem
import TreewiseModuleInterface

@testable import TreewiseUI

/// The sheet with the folders below one the user points at, and the report (ADR 0186).
@MainActor
@Suite struct SmartFilingSourceModelTests {
    let harness: SmartFilingKeeperHarness

    init() throws {
        harness = try SmartFilingKeeperHarness()
        try harness.root.makeFile("Docs/2025/Salary/a.txt", contents: "Salary")
        try harness.root.makeFile("Docs/2025/Salary/b.txt", contents: "Salary")
        try harness.root.makeFile("Docs/2025/Tax/c.txt", contents: "Tax")
    }

    private func loaded(_ source: SmartFilingSource = SmartFilingSource()) async
        -> SmartFilingSourceModel
    {
        await harness.keeper.refresh()
        let model = SmartFilingSourceModel(folder: harness.docs, source: source, isNew: true)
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
        let model = SmartFilingSourceModel(
            folder: FileItem.ID(harness.root.url("Gone").path), source: SmartFilingSource(),
            isNew: true)
        await model.load(from: harness.keeper)
        #expect(model.isUnreadable)
    }

    /// A folder Treewise learns from shows what is known of it, without looking on the disk.
    @Test func aFolderReadBeforeShowsAtOnce() async throws {
        await harness.keeper.refresh()
        await harness.keeper.learn(from: harness.docs, SmartFilingSource())
        await harness.keeper.settle()
        try harness.root.makeFolder("Docs/2025/Energy")
        try harness.root.makeFile("Docs/2025/Energy/d.txt", contents: "Energy")
        let model = SmartFilingSourceModel(
            folder: harness.docs, source: SmartFilingSource(), isNew: false)
        #expect(await model.look(from: harness.keeper), "what is known shows")
        #expect(model.selection?.lines.map(\.folder.last) == ["Salary", "Tax"])

        model.setReads(["{year}", "Tax"], false)
        await model.lookAgain(from: harness.keeper)
        #expect(model.selection?.lines.map(\.folder.last) == ["Energy", "Salary", "Tax"])
        #expect(model.selection?.lines.map(\.isRead) == [true, true, false], "the choice stays")
    }

    @Test func theFoldersAreKnownBeforeTheirDocumentsAreRead() async {
        await harness.keeper.refresh()
        await harness.gate.close()
        await harness.keeper.learn(from: harness.docs, SmartFilingSource())
        await harness.gate.untilHolding()
        #expect(harness.keeper.knownTree(of: harness.docs)?.files.count == 3)
        await harness.gate.open()
        await harness.keeper.settle()
    }

    @Test func aFolderNotReadBeforeIsLookedForOnTheDisk() async {
        await harness.keeper.refresh()
        let model = SmartFilingSourceModel(
            folder: harness.docs, source: SmartFilingSource(), isNew: true)
        #expect(model.isLooking)
        #expect(await !model.look(from: harness.keeper))
        #expect(!model.isLooking)
        #expect(model.documents == 3)
    }

    @Test func countsTheDocumentsInAFolderToWatch() async throws {
        try harness.root.makeFile("In/a.txt", contents: "Tax")
        try harness.root.makeFile("In/b.zip", contents: "")
        await harness.keeper.refresh()
        #expect(await harness.keeper.documentsThere(in: harness.inbox) == 1)
    }

    private func learned(_ change: (inout SmartFilingSource) -> Void) -> SmartFilingKeeper.Learned {
        var source = SmartFilingSource(device: "Laptop")
        change(&source)
        var learned = SmartFilingKeeper.Learned(
            folder: SmartFilingFolder(id: "1", path: "/Users/me/Docs", source: source))
        learned.status = .ready
        var knowledge = SmartFilingKnowledge(addOn: SmartFilingAddOn(id: "smartFiling", version: 1))
        knowledge.report = SmartFilingReport(
            folders: [
                .init(folders: ["A"], documents: 9, asked: 9, right: 8, sureness: .ofOne),
                .init(folders: ["B"], documents: 1, asked: 0, right: 0, sureness: .ofNone),
            ], mixups: [.init(folders: ["A"], takenFor: ["B"], documents: 1)], copies: [])
        learned.knowledge = knowledge
        return learned
    }

    private func summary(of folders: [SmartFilingReport.Folder]) -> String {
        var learned = learned { _ in }
        learned.knowledge?.report = SmartFilingReport(folders: folders, mixups: [], copies: [])
        return SmartFilingReportText.summary(of: learned)
    }

    /// The documents counted are those practised with, so they add up to the list's.
    @Test func theReportSaysHowManyDocumentsWentRight() {
        let text = SmartFilingReportText.summary(of: learned { _ in })
        #expect(text.contains("with 9 documents"))
        #expect(text.contains("8 of them (88%)"), "a share is rounded down")
    }

    @Test func theReportSaysWhatNewFilesGet() {
        func folder(_ sureness: SmartFilingSureness) -> SmartFilingReport.Folder {
            .init(folders: ["A"], documents: 9, asked: 9, right: 8, sureness: sureness)
        }
        #expect(summary(of: [folder(.ofNone)]).contains("not enough for automatic"))
        #expect(summary(of: [folder(.ofNone), folder(.ofOne)]).contains("get a suggestion"))
        #expect(summary(of: [folder(.ofOneOfThree)]).contains("a few folders to choose from"))
    }

    @Test func aFolderWithTooLittleToPractiseWithSaysSo() {
        let few = SmartFilingReport.Folder(
            folders: ["A"], documents: 1, asked: 0, right: 0, sureness: .ofNone)
        #expect(summary(of: [few]).contains("too few documents"))
        #expect(SmartFilingReportText.score(few) == nil)
    }

    @Test func aFoldersScoreIsACount() {
        let folder = SmartFilingReport.Folder(
            folders: ["A"], documents: 9, asked: 9, right: 7, sureness: .ofNone)
        #expect(SmartFilingReportText.score(folder) == "7 of 9")
        let meaning = SmartFilingReportText.meaning(ofScoreOf: folder, below: "/Users/me/Docs")
        #expect(meaning?.contains("Of the 9 documents in “A”") == true)
    }

    @Test func theFoldersThatAskForALookComeFirst() {
        func folder(_ name: String, _ right: Int, of asked: Int) -> SmartFilingReport.Folder {
            .init(folders: [name], documents: 9, asked: asked, right: right, sureness: .ofNone)
        }
        let report = SmartFilingReport(
            folders: [
                folder("All", 9, of: 9), folder("Few", 0, of: 0), folder("Half", 4, of: 8),
                folder("Most", 6, of: 8), folder("10", 0, of: 5), folder("2", 0, of: 5),
            ],
            mixups: [
                .init(folders: ["Half"], takenFor: ["Most"], documents: 1),
                .init(folders: ["Half"], takenFor: ["All"], documents: 3),
            ], copies: [])
        let folders = SmartFilingReportText.worstFirst(report)
        #expect(folders.map { $0.folders[0] } == ["2", "10", "Half", "Most", "All", "Few"])
        let names = SmartFilingFolderNames(of: folders.map(\.folders), below: "/Docs")
        #expect(
            SmartFilingReportText.confusedWith(folders[2], in: report, names: names)?.text
                == "All (3)")
        #expect(SmartFilingReportText.confusedWith(folders[3], in: report, names: names) == nil)
    }

    /// The report has to fit a screen, however many folders there are and however long
    /// their names.
    @Test func theReportNamesAFewFoldersAndCountsMore() {
        let long = "Letters and agreements about the maintenance of the building"
        func remarks(_ count: Int) -> [SmartFilingReportText.Remark] {
            var learned = learned { _ in }
            learned.knowledge?.report = SmartFilingReport(
                folders: (1...count).map {
                    .init(
                        folders: ["\($0) \(long)"], documents: 1, asked: 0, right: 0,
                        sureness: .ofNone)
                }, mixups: [], copies: [])
            return SmartFilingReportText.remarks(of: learned)
        }
        let named = remarks(1).first { $0.text.hasPrefix("Too few") }
        #expect(named?.text.contains(" … ") == true)
        #expect(named?.fullNames == "1 \(long)", "the tooltip has it whole")
        #expect(
            remarks(4).contains {
                $0.text == "4 folders have too few documents to learn from."
            })
    }

    /// Only a folder left out for its copies can be included from the report.
    @Test func theReportOffersCopiesLeftOut() {
        let remarks = SmartFilingReportText.remarks(
            of: learned {
                $0.found(copies: [["Accountant"]])
                $0.setReads(["Private"], false)
            })
        #expect(remarks.compactMap(\.copies) == [["Accountant"]])
        #expect(remarks.count == 2, "what is mixed up is in the list")
    }

    @Test func aFolderOfAnotherDeviceNamesIt() {
        let folder = learned { _ in }
        #expect(
            SmartFilingReportText.line(of: folder, on: "Studio").hasSuffix("added on Laptop"))
        #expect(!SmartFilingReportText.line(of: folder, on: "Laptop").contains("Laptop"))
    }

    /// What is kept of a folder says nothing to the user, but while making room (ADR 0192).
    @Test func aFolderSaysWhatIsKeptOnlyToMakeRoom() {
        var folder = learned { _ in }
        folder.kept = 2_000_000
        #expect(!SmartFilingReportText.line(of: folder, on: "Laptop").contains("2 MB"))
        #expect(
            SmartFilingReportText.line(of: folder, on: "Laptop", showsSize: true)
                .hasSuffix("2 MB"))
    }

    @Test func aWatchedFolderSaysWhichFilesGetASuggestion() {
        var folder = WatchedFolder(path: "/Inbox", since: .now)
        #expect(
            SmartFilingReportText.line(of: folder) == "New files in this folder get a suggestion")
        folder.includesFilesThere = true
        #expect(
            SmartFilingReportText.line(of: folder)
                == "New files and files already in this folder get a suggestion")
    }

    @Test func theRoomSaysWhatIsKeptOfTheLimit() {
        #expect(
            SmartFilingReportText.room(kept: 38_000_000) == "Storage used: 38 MB. Limit:")
        #expect(SmartFilingReportText.limit(100_000_000) == "100 MB")
    }
}
