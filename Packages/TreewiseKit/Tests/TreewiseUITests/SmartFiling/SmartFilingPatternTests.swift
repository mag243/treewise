import Foundation
import Testing
import TreewiseCore
import TreewiseModuleInterface

@testable import TreewiseUI

/// The review shows a folder's pattern in its head and the parts of each name its fields
/// filled in, as Suggest Names shows them (owner, 2026-12-21, ADR 0188).
@MainActor
@Suite struct SmartFilingPatternTests {
    private static let pattern = "Salary {counter}"
    private static let why = "no pattern recognized in this folder"
    private static let mark = SmartFilingNaming.Mark(
        range: NSRange(location: 7, length: 1), colorIndex: 0)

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

    /// Salary has a pattern that numbers its files; Tax has none and leaves names as they are.
    private func review(_ proposals: SmartFilingProposal...) async -> SmartFilingReviewModel {
        let review = SmartFilingReviewModel(proposals) { items, destination in
            guard destination.path.last == "Salary" else {
                return SmartFilingNaming(
                    names: Dictionary(
                        uniqueKeysWithValues: items.map { ($0.id, .init($0.name)) }),
                    withoutPattern: Self.why)
            }
            return SmartFilingNaming(
                pattern: Self.pattern,
                names: Dictionary(
                    uniqueKeysWithValues: items.enumerated().map {
                        ($0.element.id, .init("Salary \($0.offset)", marks: [Self.mark]))
                    }))
        }
        await review.start()
        return review
    }

    @Test func aFolderShowsThePatternItsFilesAreNamedBy() async {
        let review = await review(proposal("a.pdf", "Salary"))
        #expect(review.pattern(of: destination("Salary")) == Self.pattern)
    }

    @Test func aFolderWithoutAPatternShowsNone() async {
        let review = await review(proposal("a.pdf", "Tax"))
        #expect(review.pattern(of: destination("Tax")) == nil)
    }

    /// Where the pattern would be, the head says why there is none (ADR 0194).
    @Test func aFolderWithoutAPatternSaysWhy() async {
        let review = await review(proposal("a.pdf", "Tax"), proposal("b.pdf", "Salary"))
        #expect(review.withoutPattern(of: destination("Tax")) == Self.why)
        #expect(review.withoutPattern(of: destination("Salary")) == nil)
    }

    @Test func aNameShowsThePartsItsFieldsFilledIn() async {
        let review = await review(proposal("a.pdf", "Salary"))
        #expect(review.entries[0].marks == [Self.mark])
    }

    @Test func aTypedNameHasNoParts() async {
        let review = await review(proposal("a.pdf", "Salary"))
        review.setName("Mine.pdf", of: review.entries[0].id)
        #expect(review.entries[0].marks.isEmpty)
    }

    @Test func aFileSentToAFolderWithoutAPatternLosesItsParts() async {
        let review = await review(proposal("a.pdf", "Salary"))
        await review.choose(destination("Tax"), for: [review.entries[0].id])
        #expect(review.entries[0].marks.isEmpty)
    }
}
