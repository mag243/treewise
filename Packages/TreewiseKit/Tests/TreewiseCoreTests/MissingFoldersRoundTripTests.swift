import Foundation
import Testing
import TreewiseCore

/// A year's folder read as a template and filled in for the next year names its folders as
/// the next year writes them, so a year made alike lacks nothing (ADR 0102).
@Suite struct MissingFoldersRoundTripTests {
    private static let dutchMonths = [
        "januari", "februari", "maart", "april", "mei", "juni", "juli", "augustus",
        "september", "oktober", "november", "december",
    ]

    /// `year` with a folder for each month, each holding Facturen, and a yearly report.
    private static func year(_ year: Int) -> FolderTree {
        FolderTree(
            name: String(year),
            folders: dutchMonths.map {
                FolderTree(name: $0, folders: [FolderTree(name: "Facturen")])
            }
                + [FolderTree(name: "Jaarrapport \(year)")])
    }

    private static func contents(of tree: FolderTree) -> FolderContents {
        FolderContents(
            folders: Dictionary(
                uniqueKeysWithValues: tree.folders.map { ($0.name, contents(of: $0)) }))
    }

    private static func missing(in made: FolderTree) throws -> MissingFolders {
        let recognized = FolderStructureRecognizer.template(of: year(2026), yearAbove: nil)
        let filled = recognized.filling(folderNamed: "2027").filling(
            FolderTemplateValues(year: 2027, language: .english))
        return MissingFolders(of: filled, in: contents(of: made))
    }

    @Test func aYearMadeAlikeLacksNothingWhateverTheAppsLanguage() throws {
        #expect(try Self.missing(in: Self.year(2027)).isEmpty)
    }

    @Test func aYearWithoutAMonthLacksThatMonth() throws {
        let made = Self.year(2027)
        let without = FolderTree(name: made.name, folders: made.folders.filter { $0.name != "mei" })
        #expect(try Self.missing(in: without).paths == [["mei"]])
    }
}
