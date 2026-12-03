import Foundation
import Testing
import TreewiseCore

/// Recognizing repeating folders as a folder's structure is saved (ADR 0100, ADR 0160): sibling folders
/// that differ only in a month, a quarter or a half, a run from the first of at least 3, or
/// both halves, become one folder with `{month}`, `{quarter}` or `{half}`.
@Suite struct RepeatRecognizingTests {
    private func template(_ tree: FolderTree) throws -> FolderTree {
        FolderStructureRecognizer.template(of: tree, yearAbove: nil)
    }

    private static func year(_ names: [String], below: [String: [String]] = [:]) -> FolderTree {
        FolderTree(
            name: "2026",
            folders: names.map { name in
                FolderTree(name: name, folders: (below[name] ?? []).map { FolderTree(name: $0) })
            } + [FolderTree(name: "Tax")])
    }

    private static let englishMonths = [
        "01 January", "02 February", "03 March", "04 April", "05 May", "06 June", "07 July",
        "08 August", "09 September", "10 October", "11 November",
    ]

    @Test func aYearStillRunningBecomesOneFolderForEachMonthWithTheFoldersOfAll() throws {
        let tree = Self.year(
            Self.englishMonths,
            below: ["01 January": ["Invoices"], "03 March": ["Invoices", "Receipts"]])
        let template = try template(tree)
        #expect(template.folders.map(\.name) == ["{month:MM MMMM@en}", "Tax"])
        #expect(template.folders.first?.folders.map(\.name) == ["Invoices", "Receipts"])
        try template.checkTemplate()
        #expect(template.filling(FolderTemplateValues(year: 2027)).folders.count == 13)
    }

    @Test func aMonthAfterTheYearBecomesTheMonthField() throws {
        let tree = Self.year(["2026-01", "2026-02", "2026-03"])
        #expect(try template(tree).folders.map(\.name) == ["{year}-{month:MM}", "Tax"])
    }

    @Test func monthNamesInDutchKeepTheirLanguage() throws {
        let tree = Self.year(["januari", "februari", "maart", "april"])
        #expect(try template(tree).folders.map(\.name) == ["{month:MMMM@nl}", "Tax"])
    }

    @Test func quartersAndHalvesBecomeTheirFields() throws {
        let quarters = Self.year(["Q1", "Q2", "Q3"])
        #expect(try template(quarters).folders.map(\.name) == ["Q{quarter}", "Tax"])
        let halves = Self.year(["H1 Sales", "H2 Sales"])
        #expect(try template(halves).folders.map(\.name) == ["H{half} Sales", "Tax"])
    }

    @Test(arguments: [
        ["01 January", "02 February"],
        ["02 February", "03 March", "04 April"],
        ["01 January", "02 February", "04 April"],
        ["Q1", "Q2"],
        ["H1"],
        ["01 Intake", "02 Work", "03 Done"],
        ["Phase 1", "Phase 2", "Phase 3"],
    ])
    func leavesFoldersThatAreNoRunFromTheFirstAsTheyAre(names: [String]) throws {
        let tree = Self.year(names)
        #expect(try template(tree).folders.map(\.name) == names + ["Tax"])
    }

    @Test func recognizesNoRepeatInsideARepeatingFolder() throws {
        let months = ["01", "02", "03"]
        let tree = Self.year(
            ["Q1", "Q2", "Q3", "Q4"], below: ["Q1": months, "Q2": months, "Q3": months])
        let template = try template(tree)
        #expect(template.folders.map(\.name) == ["Q{quarter}", "Tax"])
        #expect(template.folders.first?.folders.map(\.name) == months)
        try template.checkTemplate()
    }

    @Test func keepsTheNameSettingsOfEachFolderAsTheYearIsWritten() throws {
        let names = FolderNameSettings(
            enabledModules: ["advanced"], moduleOrder: [], patterns: ["advanced": "{year} Tax"])
        let tree = FolderTree(
            name: "2026", folders: [FolderTree(name: "Tax 2026", names: names)], names: names)
        let template = try template(tree)
        #expect(template.names == names)
        #expect(template.folder(at: ["Tax {year}"])?.names == names)
    }

    @Test func aRepeatingFolderKeepsTheNameSettingsOfTheFirstMonthThatHasAny() throws {
        let names = FolderNameSettings(
            enabledModules: ["advanced"], moduleOrder: [], patterns: ["advanced": "Invoice {seq}"])
        let below = FolderNameSettings(enabledModules: ["free"], moduleOrder: [], patterns: [:])
        let tree = FolderTree(
            name: "2026",
            folders: [
                FolderTree(name: "Q1"),
                FolderTree(
                    name: "Q2", folders: [FolderTree(name: "Paid", names: below)], names: names),
                FolderTree(name: "Q3", names: below),
            ])
        let repeating = try #require(try template(tree).folders.first)
        #expect(repeating.name == "Q{quarter}")
        #expect(repeating.names == names)
        #expect(repeating.folder(at: ["Paid"])?.names == below)
    }
}
