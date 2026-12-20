import Foundation
import Testing
import TreewiseCore

/// What is read again, moved and forgotten after a folder pointed at changed (ADR 0189).
@Suite struct SmartFilingChangesTests {
    private static let date = Date(timeIntervalSince1970: 1_000_000)

    private func file(
        _ number: UInt64, _ name: String = "Deed.pdf", in folders: [String] = ["2025"],
        size: Int64 = 10, modified: Date = date
    ) -> SmartFilingFile {
        SmartFilingFile(
            key: SmartFilingFile.Key(volume: "disk", file: number), folders: folders, name: name,
            size: size, modified: modified)
    }

    private func known(_ files: SmartFilingFile...) -> [Int: SmartFilingFile] {
        Dictionary(uniqueKeysWithValues: files.enumerated().map { ($0.offset + 1, $0.element) })
    }

    @Test func aNewFileIsReadUnderANumberOfItsOwn() {
        let changes = SmartFilingChanges(
            from: known(file(1), file(2)), to: [file(1), file(2), file(3)])
        #expect(changes.toRead == [3: file(3)])
        #expect(changes.moved.isEmpty)
        #expect(changes.removed.isEmpty)
    }

    @Test func nothingChangedIsNothingToDo() {
        #expect(SmartFilingChanges(from: known(file(1)), to: [file(1)]).isEmpty)
    }

    @Test func aChangedFileIsReadAgainUnderItsNumber() {
        let changed = file(1, size: 11)
        #expect(SmartFilingChanges(from: known(file(1)), to: [changed]).toRead == [1: changed])
        let touched = file(1, modified: Self.date.addingTimeInterval(1))
        #expect(SmartFilingChanges(from: known(file(1)), to: [touched]).toRead == [1: touched])
    }

    @Test func aFileRenamedOrPutInAnotherFolderIsNotReadAgain() {
        let renamed = file(1, "Deed of sale.pdf")
        let moved = file(2, in: ["2024"])
        let changes = SmartFilingChanges(from: known(file(1), file(2)), to: [renamed, moved])
        #expect(changes.moved == [1: renamed, 2: moved])
        #expect(changes.toRead.isEmpty)
        #expect(changes.removed.isEmpty)
    }

    @Test func aFileThatIsGoneIsForgotten() {
        #expect(SmartFilingChanges(from: known(file(1), file(2)), to: [file(2)]).removed == [1])
    }

    @Test func aFileUnderTwoNamesCountsOnce() {
        let changes = SmartFilingChanges(from: [:], to: [file(1), file(1, "Same.pdf")])
        #expect(changes.toRead == [1: file(1)])
    }

    /// A folder that cannot be read for now says nothing of what is in it.
    @Test func aFileInAFolderThatCannotBeReadIsNotForgotten() {
        let known = known(file(1, in: ["2025", "Tax"]), file(2, in: ["2024"]))
        #expect(SmartFilingChanges(from: known, to: [], unreadable: [["2025"]]).removed == [2])
        #expect(SmartFilingChanges(from: known, to: [], unreadable: [[]]).removed.isEmpty)
    }

    /// A file kept only online is not downloaded to read it; one read before stays known.
    @Test func aFileOnlyOnlineIsReadOnceItIsHere() {
        let changed = file(2, size: 11)
        let changes = SmartFilingChanges(
            from: known(file(1), file(2)), to: [file(1), changed, file(3)],
            onlyOnline: [file(1).key, changed.key, file(3).key])
        #expect(changes.isEmpty)
        let moved = file(1, in: ["2024"])
        #expect(
            SmartFilingChanges(from: known(file(1)), to: [moved], onlyOnline: [moved.key]).moved
                == [1: moved])
    }

    @Test func aNumberInUseIsNotGivenAgain() {
        let changes = SmartFilingChanges(from: [7: file(1)], to: [file(2), file(3)])
        #expect(Set(changes.toRead.keys) == [8, 9])
        #expect(changes.removed == [7])
    }
}
