import Testing
import TreewiseCore
import TreewiseModuleInterface

@testable import TreewiseUI

/// The files of one folder are named together, so a series goes on from file to file
/// (ADR 0188).
@MainActor
@Suite struct SmartFilingReviewSeriesTests {
    private func destination(_ name: String) -> SmartFilingDestination {
        SmartFilingDestination(
            root: "/Docs", path: ["2025", name], isNew: false, year: 2025, share: 1,
            documents: 1, documentsOfSender: 0)
    }

    private func proposal(_ name: String, _ folder: String) -> SmartFilingProposal {
        SmartFilingProposal(
            item: FileItem(
                id: FileItem.ID("/In/\(name)"), name: name, kind: .file,
                parentID: FileItem.ID("/In"), volume: "v"),
            sureness: .ofOne, destinations: [destination(folder)], sender: nil)
    }

    /// A review whose names go on as a series would: the files asked about together are
    /// numbered in the order they come, the folder's name before the number.
    private func review(_ proposals: SmartFilingProposal...) async -> SmartFilingReviewModel {
        let review = SmartFilingReviewModel(proposals) { items, destination in
            SmartFilingNaming(
                Dictionary(
                    uniqueKeysWithValues: items.enumerated().map {
                        ($0.element.id, "\(destination.path.last ?? "") \($0.offset)")
                    }))
        }
        await review.start()
        return review
    }

    @Test func filesOfOneFolderGoOnFromFileToFile() async {
        let review = await review(
            proposal("a.pdf", "Salary"), proposal("b.pdf", "Tax"), proposal("c.pdf", "Salary"))
        #expect(review.entries.map(\.name) == ["Salary 0", "Tax 0", "Salary 1"])
    }

    @Test func aFileGivenAnotherFolderHasBothFoldersNamedAgain() async throws {
        let review = await review(
            proposal("a.pdf", "Salary"), proposal("b.pdf", "Salary"), proposal("c.pdf", "Tax"))
        await review.choose(destination("Tax"), for: [review.entries[0].id])
        #expect(review.entries.map(\.name) == ["Tax 0", "Salary 0", "Tax 1"])
    }

    @Test func aTypedNameStaysOutOfTheSeries() async throws {
        let review = await review(
            proposal("a.pdf", "Salary"), proposal("b.pdf", "Salary"), proposal("c.pdf", "Tax"))
        review.setName("Mine.pdf", of: review.entries[0].id)
        await review.choose(destination("Salary"), for: [review.entries[2].id])
        #expect(review.entries.map(\.name) == ["Mine.pdf", "Salary 0", "Salary 1"])
    }

    /// A month that is there already is said by the name, which is filed all the same, until
    /// the user gives a name (ADR 0207).
    @Test func aPeriodThatIsThereIsSaidUntilANameIsTyped() async {
        let review = SmartFilingReviewModel([proposal("a.pdf", "Salary")]) { items, _ in
            SmartFilingNaming(
                names: [
                    items[0].id: .init("Payroll 2025.05.pdf", periodNote: .alreadyThere("month"))
                ])
        }
        await review.start()
        #expect(review.entries[0].periodNote == .alreadyThere("month"))
        #expect(review.entries[0].isFiled)
        review.setName("Payroll 2025.06.pdf", of: review.entries[0].id)
        #expect(review.entries[0].periodNote == nil)
    }

    @Test func aFileLeftOutKeepsItsNumber() async throws {
        let review = await review(proposal("a.pdf", "Salary"), proposal("b.pdf", "Salary"))
        review.setIncluded(false, for: review.entries[0].id)
        #expect(review.moves.map(\.name) == ["Salary 1"])
    }

    /// A review whose names all come out the same, as two invoices of one sender on one day.
    private func sameNames(_ proposals: SmartFilingProposal...) async -> SmartFilingReviewModel {
        let review = SmartFilingReviewModel(proposals) { items, _ in
            SmartFilingNaming(
                Dictionary(uniqueKeysWithValues: items.map { ($0.id, "Invoice.pdf") }))
        }
        await review.start()
        return review
    }

    @Test func aLaterFileWithTheSameNameWaitsForAnotherName() async {
        let review = await sameNames(proposal("a.pdf", "Salary"), proposal("b.pdf", "Salary"))
        #expect(review.entries.map(\.name) == ["Invoice.pdf", "Invoice.pdf"])
        #expect(review.entries.map(\.clashes) == [false, true])
        #expect(review.moves.map(\.item.name) == ["a.pdf"])
        // The bar files nothing at once, so the review shows which name to change.
        #expect(review.onlyFolder == nil)
        review.setName("Invoice 2.pdf", of: review.entries[1].id)
        #expect(review.moves.map(\.item.name) == ["a.pdf", "b.pdf"])
        #expect(review.onlyFolder != nil)
    }

    @Test func aFileLeftOutLeavesItsNameToTheNext() async {
        let review = await sameNames(proposal("a.pdf", "Salary"), proposal("b.pdf", "Salary"))
        review.setIncluded(false, for: review.entries[0].id)
        #expect(review.entries[1].clashes == false)
        #expect(review.moves.map(\.item.name) == ["b.pdf"])
    }

    @Test func oneNameInTwoFoldersIsNoClash() async {
        let review = await sameNames(proposal("a.pdf", "Salary"), proposal("b.pdf", "Tax"))
        #expect(review.entries.map(\.clashes) == [false, false])
    }
}
