import Foundation
import Testing
import TreewiseCore
import TreewiseModuleInterface

@testable import TreewiseUI

/// What the bar says of a file's folder (ADR 0186, ADR 0188).
@MainActor
@Suite struct SmartFilingTextTests {
    private func destination(
        _ path: [String], isNew: Bool = false, documents: Int = 12, ofSender: Int = 0
    ) -> SmartFilingDestination {
        SmartFilingDestination(
            root: "/Users/me/Docs", path: path, isNew: isNew, year: nil, share: 1,
            documents: documents, documentsOfSender: ofSender)
    }

    private func entry(_ name: String, filed: String) -> SmartFilingReviewModel.Entry {
        var entry = SmartFilingReviewModel.Entry(
            proposal: SmartFilingProposal(
                item: FileItem(
                    id: FileItem.ID("/In/\(name)"), name: name, kind: .file, parentID: "/In",
                    volume: "v"),
                sureness: .ofOne, destinations: [], sender: nil),
            destination: nil, name: filed)
        entry.isIncluded = true
        return entry
    }

    @Test func aLongPathShowsItsLastTwoFolders() {
        #expect(SmartFilingText.shortPath(destination(["2025", "Salary"])) == "… › 2025 › Salary")
        #expect(SmartFilingText.shortPath(destination(["Contracts"])) == "Docs › Contracts")
        #expect(SmartFilingText.path(destination(["2025", "Salary"])) == "Docs › 2025 › Salary")
    }

    @Test func twoFoldersOfOneNameShowTheFolderAbove() {
        let names = SmartFilingText.briefNames([
            destination(["2025", "Salary"]), destination(["2024", "Salary"]),
            destination(["2025", "Tax"]),
        ])
        #expect(names == ["2025 › Salary", "2024 › Salary", "Tax"])
    }

    @Test func theReasonIsTheSenderOrTheDocumentsThere() {
        let english = SmartFilingText.reason(destination(["A"], ofSender: 3), sender: "Acme")
        #expect(english == "3 documents from Acme are there.")
        #expect(
            SmartFilingText.reason(destination(["A"]), sender: "Acme")
                == "Reads like 12 documents there.")
        #expect(
            SmartFilingText.reason(SmartFilingDestination(chosen: "/Docs"), sender: "Acme") == nil)
    }

    /// One document is said as one, also beside a name.
    @Test func oneDocumentIsSaidAsOne() {
        #expect(
            SmartFilingText.reason(destination(["A"], ofSender: 1), sender: "Acme")
                == "1 document from Acme is there.")
    }

    /// A name is the user's own: what looks like Markdown in it stays as it is.
    @Test func namesShowAsTheyAre() {
        let line = SmartFilingText.line(
            filing: entry("a.pdf", filed: "*new* [x](y)_z.pdf"), in: destination(["**A**"]))
        #expect(String(line.characters) == "File in Docs › **A** as *new* [x](y)_z.pdf")
        let strong = line.runs.filter {
            $0.inlinePresentationIntent?.contains(.stronglyEmphasized) == true
        }.map { String(line[$0.range].characters) }
        #expect(strong == ["Docs › **A**"])
    }

    @Test func aNameKeptIsNotSaid() {
        let line = SmartFilingText.line(
            filing: entry("a.pdf", filed: "a.pdf"), in: destination(["A"]))
        #expect(String(line.characters) == "File in Docs › A")
    }

    @Test func severalFilesSayWhatHasNoFolderYet() {
        func proposal(_ name: String, _ sureness: SmartFilingSureness, _ folders: [String])
            -> SmartFilingProposal
        {
            SmartFilingProposal(
                item: FileItem(
                    id: FileItem.ID("/In/\(name)"), name: name, kind: .file, parentID: "/In",
                    volume: "v"),
                sureness: sureness, destinations: folders.map { destination([$0]) }, sender: nil)
        }
        let mixed = SmartFilingReviewModel(
            [
                proposal("a", .ofOne, ["Tax"]), proposal("b", .ofOne, ["Salary"]),
                proposal("c", .ofOneOfThree, ["Tax", "Salary"]), proposal("d", .ofNone, []),
            ], nameThere: { item, _ in item.name })
        #expect(
            SmartFilingText.detail(several: mixed).hasPrefix("Tax · Salary · 1 belong"))
        #expect(
            String(SmartFilingText.line(several: mixed).characters)
                == "File 2 of the 4 selected files in 2 folders")
        let oneFolder = SmartFilingReviewModel(
            [proposal("a", .ofOne, ["Tax"]), proposal("d", .ofNone, [])],
            nameThere: { item, _ in item.name })
        #expect(
            String(SmartFilingText.line(several: oneFolder).characters)
                == "File 1 of the 2 selected files in Docs › Tax")
        #expect(
            SmartFilingText.detail(several: oneFolder) == "Treewise does not know where 1 belongs")
        let none = SmartFilingReviewModel(
            [proposal("c", .ofNone, []), proposal("d", .ofNone, [])],
            nameThere: { item, _ in item.name })
        #expect(
            String(SmartFilingText.line(several: none).characters)
                == "Treewise is not sure where these 2 files belong.")
        let same = SmartFilingReviewModel(
            [proposal("a", .ofOne, ["Tax"]), proposal("b", .ofOne, ["Tax"])],
            nameThere: { item, _ in item.name })
        #expect(
            String(SmartFilingText.line(several: same).characters) == "File 2 files in Docs › Tax")
    }
}
