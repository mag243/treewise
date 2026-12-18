import Foundation
import Testing
import TreewiseCore

/// Recognizing a folder's structure as it is saved as a template (ADR 0091, ADR 0160): a
/// year folder and the year in the names below it become `{year}`.
@Suite struct FolderStructureRecognizerTests {
    private static let year2026 = FolderTree(
        name: "2026",
        folders: [
            FolderTree(name: "Tax", folders: [FolderTree(name: "Return 2026")]),
            FolderTree(name: "Summary 2026"),
            FolderTree(name: "2026-Q1"),
            FolderTree(name: "Room 20261"),
        ])

    @Test func writesAYearFolderAndTheYearInTheNamesBelowItAsTheYearField() throws {
        let template = FolderStructureRecognizer.template(of: Self.year2026, yearAbove: nil)
        #expect(template.name == "{year}")
        #expect(
            template.folders.map(\.name) == [
                "{year}-Q1", "Room 20261", "Summary {year}", "Tax",
            ], "a longer number is no year")
        #expect(template.folders.last?.folders.map(\.name) == ["Return {year}"])
    }

    @Test func takesTheYearOfTheNearestYearFolderAbove() throws {
        let tree = FolderTree(
            name: "Archive",
            folders: [
                FolderTree(name: "2019", folders: [FolderTree(name: "Report 2019")]),
                FolderTree(name: "Report 2020"),
            ])
        let template = FolderStructureRecognizer.template(of: tree, yearAbove: nil)
        #expect(template.folders.map(\.name) == ["{year}", "Report 2020"], "no year above it")
        #expect(template.folders.first?.folders.map(\.name) == ["Report {year}"])
    }

    @Test func leavesAYearOutsideItsRangeAsItIs() throws {
        let tree = FolderTree(name: "1850", folders: [FolderTree(name: "Map 1850")])
        let template = FolderStructureRecognizer.template(of: tree, yearAbove: nil)
        #expect(template == tree)
    }

    @Test func writesTheYearOfThePathAboveAsTheYearField() throws {
        let tax = FolderTree(name: "Tax", folders: [FolderTree(name: "Returns 2026")])
        let template = FolderStructureRecognizer.template(of: tax, yearAbove: 2026)
        #expect(template.name == "Tax")
        #expect(template.folders.map(\.name) == ["Returns {year}"])
    }

    @Test func makesATemplateThatTreewiseFillsInWithAnyYear() throws {
        let template = FolderStructureRecognizer.template(of: Self.year2026, yearAbove: nil)
        let folders = template.filling(year: 2027)
        #expect(folders.name == "2027")
        #expect(folders.folders.map(\.name).contains("Summary 2027"))
    }

    /// Years side by side are one year in the template, with the folders of them all
    /// (ADR 0181).
    @Test func writesYearFoldersSideBySideAsOneYearWithTheFoldersOfAll() throws {
        let archive = FolderTree(
            name: "Archive",
            folders: [
                FolderTree(
                    name: "2024",
                    folders: [
                        FolderTree(name: "Bank"),
                        FolderTree(name: "Tax", folders: [FolderTree(name: "Return 2024")]),
                    ]),
                FolderTree(
                    name: "2025",
                    folders: [
                        FolderTree(name: "Bank"), FolderTree(name: "Insurance"),
                        FolderTree(
                            name: "Tax",
                            folders: [FolderTree(name: "Return 2025"), FolderTree(name: "Letters")]),
                    ]),
                FolderTree(name: "Notes"),
            ])
        let template = FolderStructureRecognizer.template(of: archive, yearAbove: nil)
        #expect(template.folders.map(\.name) == ["{year}", "Notes"])
        let year = try #require(template.folders.first)
        #expect(year.folders.map(\.name) == ["Bank", "Insurance", "Tax"])
        #expect(year.folders.last?.folders.map(\.name) == ["Letters", "Return {year}"])
        #expect(throws: Never.self) { try template.checkTemplate() }
    }
}
