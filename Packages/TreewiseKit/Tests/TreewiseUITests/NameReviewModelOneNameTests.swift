import Foundation
import Testing
import TreewiseCore
import TreewiseModuleInterface
import TreewiseTestSupport

@testable import TreewiseUI

/// Never one name for two files: a series goes on through the list, and a later file whose
/// values give a name an earlier one got keeps its own (ADR 0064).
extension NameReviewModelTests {
    @Test func onlyALaterFileWhoseValuesGiveTheSameNameSaysSo() async {
        let first = addFile("a.txt")
        let second = addFile("b.txt")
        let model = await model(host())
        #expect(model.conflicts[first.id] == nil)
        #expect(model.conflicts[second.id] == .duplicateInBatch)
        model.approveAll()
        #expect(model.session?.entry(first.id)?.state == .approved)
        #expect(model.session?.entry(second.id)?.state != .approved)
    }

    @Test func aSeriesGoesOnFromFileToFile() async {
        _ = addFile("Doc 5.txt")
        let first = addFile("a.txt")
        let second = addFile("b.txt")
        let model = await model(host(), scope: .selection, selection: [first, second])
        await model.setTemplate(Self.free, to: "Doc {seq}")
        #expect(model.session?.entry(first.id)?.currentName == "Doc 6.txt")
        #expect(model.session?.entry(second.id)?.currentName == "Doc 7.txt")
        #expect(model.conflicts.isEmpty)
    }

    /// Two files of one month: a period does not count on by itself, as a file's date says
    /// which it is; the later one has the next period one step away (ADR 0207).
    @Test func ofTwoFilesOfOneMonthTheLaterIsOfferedTheNextMonth() async {
        let first = addFile("a.txt")
        let second = addFile("b.txt")
        let date = SuggestedDate(year: 2026, month: 12, day: 1, source: .fileSystem)
        let model = await model(host(), suggestedDate: date)
        await model.setTemplate(Self.free, to: "Doc {year}.{month}")
        let name = model.session?.entry(first.id)?.currentName
        #expect(name == "Doc 2026.12.txt")
        #expect(model.session?.entry(first.id)?.currentPeriodNote == nil)
        #expect(model.session?.entry(second.id)?.currentName == name)
        #expect(model.session?.entry(second.id)?.currentPeriodNote == .alreadyThere("month"))
        #expect(model.conflicts[second.id] == .duplicateInBatch)
        model.step(second.id, by: .next)
        #expect(model.session?.entry(second.id)?.currentName == "Doc 2027.01.txt")
        #expect(model.session?.entry(second.id)?.currentPeriodNote == nil)
        #expect(model.conflicts.isEmpty)
    }

    @Test func aSeriesClosesUpWhenAnEarlierFileLeavesIt() async {
        _ = addFile("Doc 5.txt")
        let first = addFile("a.txt")
        let second = addFile("b.txt")
        let model = await model(host())
        await model.setTemplate(Self.free, to: "Doc {seq}")
        #expect(model.session?.entry(second.id)?.currentName == "Doc 7.txt")
        await model.alwaysSkip(first.id)
        #expect(model.session?.entry(second.id)?.currentName == "Doc 6.txt")
    }

    /// The first of two files that want a name the folder has hears that the folder has it.
    @Test func theFirstOfTwoStillHearsTheFolderHasTheName() async {
        let first = addFile("a.txt")
        let second = addFile("b.txt")
        _ = addFile("Doc New.txt")
        let model = await model(host(), scope: .selection, selection: [first, second])
        #expect(model.conflicts[first.id] == .nameTaken("Doc New.txt"))
        #expect(model.conflicts[second.id] != nil)
    }

    /// An approval stays where the name it was given for stays.
    @Test func anApprovedNumberStaysApprovedWhenALaterFileLeaves() async {
        _ = addFile("Doc 5.txt")
        let first = addFile("a.txt")
        let second = addFile("b.txt")
        let third = addFile("c.txt")
        let model = await model(host())
        await model.setTemplate(Self.free, to: "Doc {seq}")
        #expect(model.approve(second.id) == nil)
        await model.alwaysSkip(third.id)
        #expect(model.session?.entry(first.id)?.currentName == "Doc 6.txt")
        #expect(model.session?.entry(second.id)?.currentName == "Doc 7.txt")
        #expect(model.session?.entry(second.id)?.state == .approved)
    }

    /// A file the user skipped stays skipped when the series counts on differently, so
    /// Approve All leaves it alone.
    @Test func aSkippedFileStaysSkippedWhenTheSeriesChanges() async {
        _ = addFile("Doc 5.txt")
        let first = addFile("a.txt")
        _ = addFile("b.txt")
        let third = addFile("c.txt")
        let model = await model(host())
        await model.setTemplate(Self.free, to: "Doc {seq}")
        #expect(model.session?.entry(third.id)?.currentName == "Doc 8.txt")
        model.skip(third.id)
        model.edit(first.id, to: "Cover.txt")
        #expect(model.session?.entry(third.id)?.state == .skipped)
        model.approveAll()
        #expect(model.session?.entry(third.id)?.state == .skipped)
    }
}
