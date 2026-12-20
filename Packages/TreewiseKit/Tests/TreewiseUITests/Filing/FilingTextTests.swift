import Foundation
import Testing
import TreewiseCore
import TreewiseModuleInterface

@testable import TreewiseUI

/// What the bar says of a file's folder (ADR 0186, ADR 0188).
@MainActor
@Suite struct FilingTextTests {
    private func destination(
        _ path: [String], isNew: Bool = false, documents: Int = 12, ofSender: Int = 0
    ) -> FilingDestination {
        FilingDestination(
            root: "/Users/me/Docs", path: path, isNew: isNew, year: nil, share: 1,
            documents: documents, documentsOfSender: ofSender)
    }

    private func entry(_ name: String, filed: String) -> FilingReviewModel.Entry {
        var entry = FilingReviewModel.Entry(
            proposal: FilingProposal(
                item: FileItem(
                    id: FileItem.ID("/In/\(name)"), name: name, kind: .file, parentID: "/In",
                    volume: "v"),
                sureness: .ofOne, destinations: [], sender: nil),
            destination: nil, name: filed)
        entry.isIncluded = true
        return entry
    }

    @Test func aLongPathShowsItsLastTwoFolders() {
        #expect(FilingText.shortPath(destination(["2025", "Salary"])) == "… › 2025 › Salary")
        #expect(FilingText.shortPath(destination(["Contracts"])) == "Docs › Contracts")
        #expect(FilingText.path(destination(["2025", "Salary"])) == "Docs › 2025 › Salary")
    }

    @Test func twoFoldersOfOneNameShowTheFolderAbove() {
        let names = FilingText.briefNames([
            destination(["2025", "Salary"]), destination(["2024", "Salary"]),
            destination(["2025", "Tax"]),
        ])
        #expect(names == ["2025 › Salary", "2024 › Salary", "Tax"])
    }

    @Test func theReasonIsTheSenderOrTheDocumentsThere() {
        let english = FilingText.reason(destination(["A"], ofSender: 3), sender: "Acme")
        #expect(english == "3 documents from Acme are there.")
        #expect(
            FilingText.reason(destination(["A"]), sender: "Acme")
                == "Reads like 12 documents there.")
        #expect(FilingText.reason(FilingDestination(chosen: "/Docs"), sender: "Acme") == nil)
    }

    /// One document is said as one, also beside a name.
    @Test func oneDocumentIsSaidAsOne() {
        #expect(
            FilingText.reason(destination(["A"], ofSender: 1), sender: "Acme")
                == "1 document from Acme is there.")
    }

    /// A name is the user's own: what looks like Markdown in it stays as it is.
    @Test func namesShowAsTheyAre() {
        let line = FilingText.line(
            filing: entry("a.pdf", filed: "*new* [x](y)_z.pdf"), in: destination(["**A**"]))
        #expect(String(line.characters) == "File in Docs › **A** as *new* [x](y)_z.pdf")
        let strong = line.runs.filter {
            $0.inlinePresentationIntent?.contains(.stronglyEmphasized) == true
        }.map { String(line[$0.range].characters) }
        #expect(strong == ["Docs › **A**"])
    }

    @Test func aNameKeptIsNotSaid() {
        let line = FilingText.line(filing: entry("a.pdf", filed: "a.pdf"), in: destination(["A"]))
        #expect(String(line.characters) == "File in Docs › A")
    }

    @Test func severalFilesSayWhatHasNoFolderYet() {
        func proposal(_ name: String, _ sureness: FilingSureness, _ folders: [String])
            -> FilingProposal
        {
            FilingProposal(
                item: FileItem(
                    id: FileItem.ID("/In/\(name)"), name: name, kind: .file, parentID: "/In",
                    volume: "v"),
                sureness: sureness, destinations: folders.map { destination([$0]) }, sender: nil)
        }
        let mixed = FilingReviewModel(
            [
                proposal("a", .ofOne, ["Tax"]), proposal("b", .ofOne, ["Salary"]),
                proposal("c", .ofOneOfThree, ["Tax", "Salary"]), proposal("d", .ofNone, []),
            ], nameThere: { item, _ in item.name })
        #expect(
            FilingText.detail(several: mixed).hasPrefix("Tax · Salary · 1 belong"))
        #expect(
            String(FilingText.line(several: mixed).characters)
                == "File 2 of the 4 selected files in 2 folders")
        let oneFolder = FilingReviewModel(
            [proposal("a", .ofOne, ["Tax"]), proposal("d", .ofNone, [])],
            nameThere: { item, _ in item.name })
        #expect(
            String(FilingText.line(several: oneFolder).characters)
                == "File 1 of the 2 selected files in Docs › Tax")
        #expect(
            FilingText.detail(several: oneFolder) == "Treewise does not know where 1 belongs")
        let none = FilingReviewModel(
            [proposal("c", .ofNone, []), proposal("d", .ofNone, [])],
            nameThere: { item, _ in item.name })
        #expect(
            String(FilingText.line(several: none).characters)
                == "Treewise is not sure where these 2 files belong.")
        let same = FilingReviewModel(
            [proposal("a", .ofOne, ["Tax"]), proposal("b", .ofOne, ["Tax"])],
            nameThere: { item, _ in item.name })
        #expect(
            String(FilingText.line(several: same).characters) == "File 2 files in Docs › Tax")
    }
}
