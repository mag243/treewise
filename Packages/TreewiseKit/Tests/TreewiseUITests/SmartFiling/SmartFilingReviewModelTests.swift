import Testing
import TreewiseCore
import TreewiseModuleInterface

@testable import TreewiseUI

/// The review of several files: by the folder each goes to (ADR 0188).
@MainActor
@Suite struct SmartFilingReviewModelTests {
    private func destination(_ name: String) -> SmartFilingDestination {
        SmartFilingDestination(
            root: "/Docs", path: ["2025", name], isNew: false, year: 2025, share: 1,
            documents: 1, documentsOfSender: 0)
    }

    private func proposal(
        _ name: String, _ sureness: SmartFilingSureness, _ folders: [String],
        in folder: String = "/In"
    ) -> SmartFilingProposal {
        SmartFilingProposal(
            item: FileItem(
                id: FileItem.ID("\(folder)/\(name)"), name: name, kind: .file,
                parentID: FileItem.ID(folder), volume: "v"),
            sureness: sureness, destinations: folders.map(destination), sender: nil)
    }

    private func review(_ proposals: SmartFilingProposal...) async -> SmartFilingReviewModel {
        let review = SmartFilingReviewModel(proposals) { items, destination in
            SmartFilingNaming(
                Dictionary(
                    uniqueKeysWithValues: items.map {
                        ($0.id, "\(destination.path.last ?? "") \($0.name)")
                    }))
        }
        await review.start()
        return review
    }

    @Test func groupsByFolderWithWhatNeedsAChoiceFirst() async {
        let review = await review(
            proposal("what.pdf", .ofNone, []), proposal("a.pdf", .ofOne, ["Salary"]),
            proposal("b.pdf", .ofOneOfThree, ["Tax", "Salary"]),
            proposal("c.pdf", .ofOne, ["Salary"]))
        let groups = review.groups
        #expect(groups.count == 3)
        guard case .several(let several) = groups[0], case .folder(_, let filed) = groups[1],
            case .unknown(let unknown) = groups[2]
        else {
            Issue.record("the groups are in another order")
            return
        }
        #expect(several.map(\.item.name) == ["b.pdf"])
        #expect(filed.map(\.name) == ["Salary a.pdf", "Salary c.pdf"])
        #expect(unknown.map(\.name) == ["what.pdf"])
        #expect(review.moves.count == 2)
        #expect(review.onlyFolder == nil)
    }

    @Test func aFileGivenAnotherFolderMovesThereAndGetsItsNameThere() async {
        let review = await review(
            proposal("a.pdf", .ofOne, ["Salary"]), proposal("b.pdf", .ofNone, []))
        await review.choose(destination("Tax"), for: review.entries.map(\.id))
        #expect(review.onlyFolder?.path == ["2025", "Tax"])
        #expect(review.entries.map(\.name) == ["Tax a.pdf", "Tax b.pdf"])
    }

    /// A file Treewise knows nothing of has no menu of folders until the user gave it one.
    @Test func offersFoldersOnceThereAreAny() async {
        let review = await review(
            proposal("a.pdf", .ofOne, ["Salary"]), proposal("b.pdf", .ofNone, ["Tax"]),
            proposal("c.pdf", .ofNone, []))
        #expect(review.entries.map(\.offersFolders) == [true, true, false])
        await review.choose(destination("Tax"), for: [review.entries[2].id])
        #expect(review.entries[2].offersFolders)
    }

    /// A folder still to be made takes its template's name settings along to filing (ADR 0189).
    @Test func aMoveToAFolderToBeMadeCarriesItsNameSettings() async throws {
        let names = FolderNameSettings(enabledModules: ["p"], moduleOrder: [], patterns: [:])
        let review = await review(proposal("a.pdf", .ofOne, ["Salary"]))
        var new = SmartFilingDestination(
            root: "/Docs", path: ["2026", "Salary"], isNew: true, year: 2026, share: 1,
            documents: 1, documentsOfSender: 0)
        new.isMadeByTemplate = true
        new.nameSettings = names
        await review.choose(new, for: review.entries.map(\.id))
        #expect(review.moves.first?.nameSettings == names)
    }

    @Test func aTypedNameStaysWithAnotherFolder() async throws {
        let review = await review(proposal("a.pdf", .ofOne, ["Salary"]))
        let id = try #require(review.entries.first?.id)
        review.setName("Mine.pdf", of: id)
        await review.choose(destination("Tax"), for: [id])
        #expect(review.moves.first?.name == "Mine.pdf")
        #expect(review.moves.first?.path == ["2025", "Tax"])
    }

    @Test func aFileLeftOutOrWithoutAUsableNameIsNotFiled() async throws {
        let review = await review(
            proposal("a.pdf", .ofOne, ["Salary"]), proposal("b.pdf", .ofOne, ["Salary"]))
        review.setIncluded(false, for: review.entries[0].id)
        #expect(review.moves.map(\.item.name) == ["b.pdf"])
        review.setName("", of: review.entries[1].id)
        #expect(review.moves.isEmpty)
        #expect(review.onlyFolder != nil)
    }

    @Test func aCopyChangesWithoutChangingWhatItWasMadeFrom() async {
        let shown = await review(
            proposal("a.pdf", .ofOne, ["Salary"]), proposal("b.pdf", .ofNone, []))
        let copy = shown.copy()
        #expect(copy.entries == shown.entries)
        copy.setIncluded(false, for: copy.entries[0].id)
        await copy.choose(destination("Tax"), for: [copy.entries[1].id])
        #expect(copy.moves.map(\.name) == ["Tax b.pdf"])
        #expect(shown.moves.map(\.name) == ["Salary a.pdf"])
    }

    @Test func aFileWhereItBelongsStaysThere() async {
        let review = await review(
            proposal("a.pdf", .ofOne, ["Salary"], in: "/Docs/2025/Salary"))
        #expect(review.moves.isEmpty)
    }
}
