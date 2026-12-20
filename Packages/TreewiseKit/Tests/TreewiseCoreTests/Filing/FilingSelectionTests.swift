import Foundation
import Testing
import TreewiseCore

/// What of a folder pointed at is read, as its sheet shows it (ADR 0186).
@Suite struct FilingSelectionTests {
    private static func files(_ count: Int, in folders: [String], from first: UInt64)
        -> [FilingFile]
    {
        (0..<UInt64(count)).map {
            FilingFile(
                key: .init(volume: "disk", file: first + $0), folders: folders, name: "\($0).pdf",
                size: 1, modified: Date(timeIntervalSince1970: 0))
        }
    }

    private static let tree = FilingTree(
        folders: [
            [], ["Contracts"], ["2018"], ["2018", "Tax"], ["2024"], ["2024", "Tax"], ["2025"],
            ["2025", "Tax"], ["2025", "Tax", "Letters"],
        ],
        files: files(2, in: ["Contracts"], from: 0) + files(5, in: ["2018", "Tax"], from: 10)
            + files(3, in: ["2024", "Tax"], from: 20) + files(4, in: ["2025", "Tax"], from: 30)
            + files(1, in: ["2025", "Tax", "Letters"], from: 40),
        otherTypes: [["2025", "Tax"]: ["docx": 3], ["2018", "Tax"]: ["docx": 9], []: ["zip": 1]])

    @Test func aFolderOfEveryYearIsOneLine() {
        let lines = FilingSelection(of: Self.tree, by: FilingSource()).lines
        #expect(
            lines.map(\.folder) == [
                ["{year}", "Tax"], ["{year}", "Tax", "Letters"], ["Contracts"],
            ])
        #expect(lines.map(\.documents) == [7, 1, 2])
        #expect(lines.allSatisfy { $0.isRead && !$0.isLeftOutAbove })
    }

    /// The months of every year are one line too (ADR 0190).
    @Test func aFolderOfEveryMonthIsOneLine() {
        let months = [["2025", "01"], ["2025", "02"], ["2026", "03"]]
        let tree = FilingTree(
            folders: [[], ["2025"], ["2026"]] + months,
            files: months.enumerated().flatMap { Self.files(2, in: $1, from: UInt64($0 * 10)) })
        let lines = FilingSelection(of: tree, by: FilingSource()).lines
        #expect(lines.map(\.folder) == [["{year}", "{month:MM}"]])
        #expect(lines.map(\.documents) == [6])
    }

    @Test func aMonthLeftOutIsLeftOutInEveryMonth() {
        let months = [["2025", "01"], ["2025", "02"], ["2026", "03"]]
        let tree = FilingTree(
            folders: [[], ["2025"], ["2026"]] + months,
            files: months.enumerated().flatMap { Self.files(2, in: $1, from: UInt64($0 * 10)) })
        var source = FilingSource()
        source.leftOut = [["{year}", "{month:MM}"]]
        #expect(FilingSelection(of: tree, by: source).files.isEmpty)
    }

    @Test func countsWhatIsReadAndWhatIsOfEarlierYears() {
        let selection = FilingSelection(of: Self.tree, by: FilingSource())
        #expect(selection.files.count == 10)
        #expect(selection.earlierDocuments == 5)
        #expect(selection.years == 2021...2025)
    }

    @Test func aFolderLeftOutTakesWhatIsInItAlong() {
        var source = FilingSource()
        source.setReads(["{year}", "Tax"], false)
        let selection = FilingSelection(of: Self.tree, by: source)
        #expect(selection.files.count == 2)
        #expect(selection.lines.map(\.isRead) == [false, false, true])
        #expect(selection.lines.map(\.isLeftOutAbove) == [false, true, false])
    }

    @Test func countsTheOtherTypesWhereItReads() {
        let selection = FilingSelection(of: Self.tree, by: FilingSource())
        #expect(selection.otherTypes == ["docx": 3, "zip": 1])
    }

    @Test func aTreeWithoutYearsHasNoYears() {
        let tree = FilingTree(folders: [["A"]], files: Self.files(1, in: ["A"], from: 0))
        #expect(FilingSelection(of: tree, by: FilingSource()).years == nil)
    }
}
