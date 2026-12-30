import Foundation
import Testing

@testable import TreewiseCore

/// When an answer from the list of a location is worth telling (ADR 0218).
@Suite struct CatalogQuestionTests {
    private let date = Date(timeIntervalSinceReferenceDate: 0)

    private func file(_ name: String) -> FileItem {
        FileItem(
            id: FileItem.ID("/drive/\(name)"), name: name, kind: .file, parentID: "/drive",
            volume: VolumeID("/"))
    }

    private func question() -> CatalogQuestion {
        CatalogQuestion(
            folder: "/drive", includesHidden: false, most: 10, readsUnlisted: false,
            fits: { $0.name.contains("invoice") })
    }

    /// Whether the answer is new after the drive's folder was read again, each time with `names`.
    private func areNew(_ readings: [[String]]) -> [Bool] {
        var question = question()
        var known = FolderListings()
        return readings.map { names in
            known.set(names.map(file), of: "/drive", at: date)
            let state = CatalogState(known: known, failed: [:], isWalking: true, isFull: false)
            let limits = CatalogLimits(dueBefore: date, retryBefore: date)
            return question.answer(from: state, limits: limits).isNew
        }
    }

    @Test func aFolderWithNothingThatFitsIsNoNews() {
        #expect(areNew([["notes"], ["notes", "budget"]]) == [false, false])
    }

    @Test func aFolderReadAgainWithTheSameItemsIsNoNews() {
        #expect(areNew([["invoice 1"], ["invoice 1", "notes"]]) == [true, false])
    }

    @Test func whatCameOrWentIsNews() {
        #expect(areNew([["invoice 1"], ["invoice 1", "invoice 2"], []]) == [true, true, true])
    }
}
