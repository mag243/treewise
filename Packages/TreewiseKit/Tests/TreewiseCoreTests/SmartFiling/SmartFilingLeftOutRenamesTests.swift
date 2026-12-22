import Testing

@testable import TreewiseCore

/// A folder left out that is renamed stays left out: it is found again by its file
/// identifier, and the line follows its new name (ADR 0189).
@Suite struct SmartFilingLeftOutRenamesTests {
    private static let year = SmartFilingYear.mark
    private let privateKey = SmartFilingFile.Key(volume: "disk", file: 7)
    private let olderKey = SmartFilingFile.Key(volume: "disk", file: 8)

    private func tree(_ folders: [[String]: SmartFilingFile.Key]) -> SmartFilingTree {
        var tree = SmartFilingTree(folders: [[]] + Array(folders.keys))
        tree.folderKeys = folders
        return tree
    }

    private var source: SmartFilingSource {
        var source = SmartFilingSource()
        source.setReads([Self.year, "Private"], false)
        return source
    }

    @Test func remembersTheFoldersALineStandsFor() {
        let found = SmartFilingLeftOutRenames.follow(
            source, in: tree([["2025"]: olderKey, ["2025", "Private"]: privateKey]), known: [:])
        #expect(found.known == [privateKey: [[Self.year, "Private"]]])
        #expect(found.source == source)
    }

    @Test func aLineFollowsItsFolderRenamed() {
        let found = SmartFilingLeftOutRenames.follow(
            source, in: tree([["2025"]: olderKey, ["2025", "Personal"]: privateKey]),
            known: [privateKey: [[Self.year, "Private"]]])
        #expect(found.source.leftOut == [[Self.year, "Personal"]])
        #expect(
            found.known == [privateKey: [[Self.year, "Private"], [Self.year, "Personal"]]],
            "both, until the settings hold the new line")
    }

    /// Where another year still has a folder by the old name, the old line stays for it.
    @Test func theOldLineStaysWhileAFolderHasItsName() {
        let otherKey = SmartFilingFile.Key(volume: "disk", file: 9)
        let found = SmartFilingLeftOutRenames.follow(
            source,
            in: tree([
                ["2025"]: olderKey, ["2025", "Personal"]: privateKey,
                ["2024", "Private"]: otherKey,
            ]),
            known: [privateKey: [[Self.year, "Private"]], otherKey: [[Self.year, "Private"]]])
        #expect(found.source.leftOut == [[Self.year, "Private"], [Self.year, "Personal"]])
    }

    /// A folder the user ticks is not followed: only those left out are.
    @Test func aLineTickedAgainIsNotFollowed() {
        var ticked = source
        ticked.setReads([Self.year, "Private"], true)
        let found = SmartFilingLeftOutRenames.follow(
            ticked, in: tree([["2025", "Personal"]: privateKey]),
            known: [privateKey: [[Self.year, "Private"]]])
        #expect(found.source.leftOut.isEmpty)
        #expect(found.known.isEmpty)
    }

    /// Learning can stop before the followed line is kept in the folder's settings: the next
    /// time follows the same rename again, from the old line.
    @Test func aRenameIsFollowedAgainWhileTheSettingsHaveTheOldLine() {
        let renamed = tree([["2025"]: olderKey, ["2025", "Personal"]: privateKey])
        let before = SmartFilingLeftOutRenames.follow(
            source, in: tree([["2025", "Private"]: privateKey]), known: [:])
        let first = SmartFilingLeftOutRenames.follow(source, in: renamed, known: before.known)
        let second = SmartFilingLeftOutRenames.follow(source, in: renamed, known: first.known)
        #expect(second.source.leftOut == [[Self.year, "Personal"]])
    }

    @Test func aSecondRenameIsFollowedFromEitherLine() {
        let before = SmartFilingLeftOutRenames.follow(
            source, in: tree([["2025", "Private"]: privateKey]), known: [:])
        let first = SmartFilingLeftOutRenames.follow(
            source, in: tree([["2025", "Personal"]: privateKey]), known: before.known)
        let again = tree([["2025", "Mine"]: privateKey])
        for settings in [source, first.source] {
            let second = SmartFilingLeftOutRenames.follow(settings, in: again, known: first.known)
            #expect(second.source.leftOut == [[Self.year, "Mine"]])
        }
    }
}
