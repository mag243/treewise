import Foundation
import Testing
import TreewiseCore
import TreewiseFileSystem
import TreewiseModuleInterface
import TreewiseTestSupport

@testable import TreewiseUI

/// From an add-on's advice to folders that are there (ADR 0189).
@Suite struct SmartFilingDestinationsTests {
    private let root: TempDirectory

    init() throws {
        root = try TempDirectory()
        for folder in ["2025/Salary", "2024/Salary", "2025/Tax", "2025/Insurance"] {
            try root.makeFolder(folder)
        }
        try root.makeFile("scan.pdf")
    }

    private func place(_ name: String, year: Int? = 2025, otherYear: Int? = nil) -> SmartFilingPlace
    {
        SmartFilingPlace(
            id: "A", folders: ["{year}", name], year: year, otherYear: otherYear, share: 1,
            documents: 8, documentsOfSender: 3)
    }

    private func proposal(
        _ sureness: SmartFilingSureness, _ places: [SmartFilingPlace],
        templates: [FolderTemplate] = []
    ) async throws -> SmartFilingProposal {
        let fileSystem = LocalFileSystem()
        let item = try await fileSystem.item(at: FileItem.ID(root.url("scan.pdf").path))
        return await SmartFilingDestinations(
            fileSystem: fileSystem, roots: ["A": FileItem.ID(root.path)], templates: templates
        ).proposal(
            for: item, by: SmartFilingAdvice(sureness: sureness, places: places, sender: "Acme"))
    }

    @Test func aPlaceIsItsFolderInItsYear() async throws {
        let proposal = try await proposal(.ofOne, [place("Salary"), place("Tax")])
        #expect(proposal.only?.folder.rawValue == root.path + "/2025/Salary")
        #expect(proposal.only?.isNew == false)
        #expect(proposal.only?.documentsOfSender == 3)
        #expect(proposal.destinations.count == 2)
        #expect(proposal.sender == "Acme")
    }

    /// A folder nobody asked for is not made (ADR 0185).
    @Test func aMissingFolderIsDroppedAndNothingIsSure() async throws {
        let proposal = try await proposal(.ofOne, [place("Salary", year: 2023), place("Tax")])
        #expect(proposal.sureness == .ofNone)
        #expect(proposal.only == nil)
        #expect(proposal.destinations.map(\.path) == [["2025", "Tax"]])
    }

    @Test func aMissingFolderATemplateHasIsNew() async throws {
        let template = FolderTemplate(
            id: "t", name: "Year",
            root: FolderTree(name: "{year}", folders: [FolderTree(name: "Salary")]))
        let proposal = try await proposal(
            .ofOne, [place("Salary", year: 2027)], templates: [template])
        #expect(proposal.only?.isNew == true)
        #expect(proposal.only?.path == ["2027", "Salary"])
        #expect(proposal.only?.isMadeByTemplate == true)
    }

    /// A folder a template makes comes with the name settings it gives it (ADR 0189).
    @Test func aMissingFolderComesWithItsTemplatesNameSettings() async throws {
        let names = FolderNameSettings(
            enabledModules: ["patterns"], moduleOrder: [], patterns: ["patterns": "Scan {seq}"])
        let template = FolderTemplate(
            id: "t", name: "Year",
            root: FolderTree(name: "{year}", folders: [FolderTree(name: "Salary", names: names)]))
        let new = try await proposal(.ofOne, [place("Salary", year: 2027)], templates: [template])
        #expect(new.only?.nameSettings == names)
        let there = try await proposal(.ofOne, [place("Salary")], templates: [template])
        #expect(there.only?.nameSettings == nil)
        #expect(there.only?.isMadeByTemplate == false)
    }

    @Test func oneOfThreeThatLostOneIsSureOfNone() async throws {
        let sure = try await proposal(
            .ofOneOfThree, [place("Salary"), place("Tax"), place("Insurance"), place("Gone")])
        #expect(sure.sureness == .ofOneOfThree, "only the first three count")
        #expect(sure.several.count == 3)
        let lost = try await proposal(
            .ofOneOfThree, [place("Salary"), place("Gone"), place("Insurance")])
        #expect(lost.sureness == .ofNone)
        #expect(lost.several.isEmpty)
    }

    @Test func theOtherYearOfADocumentComesNext() async throws {
        let proposal = try await proposal(.ofOne, [place("Salary", otherYear: 2024), place("Tax")])
        #expect(
            proposal.destinations.map(\.path) == [
                ["2025", "Salary"], ["2024", "Salary"], ["2025", "Tax"],
            ])
        #expect(proposal.sureness == .ofOne)
    }

    @Test func aFolderOfAYearWithoutOneIsNone() async throws {
        let proposal = try await proposal(.ofNone, [place("Salary", year: nil)])
        #expect(proposal.destinations.isEmpty)
    }

    @Test func aFolderNotPointedAtIsNone() async throws {
        let other = SmartFilingPlace(
            id: "B", folders: [], year: nil, share: 1, documents: 1, documentsOfSender: 0)
        #expect(try await proposal(.ofOne, [other]).destinations.isEmpty)
    }
}
