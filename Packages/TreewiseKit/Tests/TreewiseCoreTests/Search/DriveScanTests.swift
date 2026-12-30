import Foundation
import Testing
import TreewiseTestSupport

@testable import TreewiseCore

@Suite struct DriveScanTests {
    let disk = SlowDisk()

    private func scan(width: Int) async -> DriveScan {
        await DriveScan.run(
            root: "documents", width: width, includesHidden: false,
            read: { [disk] in try await disk.read($0) })
    }

    @Test func readsEveryFolderOnce() async {
        let scan = await scan(width: 6)
        #expect(scan.folders == disk.reads.count)
        #expect(Set(disk.reads).count == disk.reads.count)
        #expect(disk.reads.contains("invoices"))
        #expect(scan.readings.count == scan.folders)
        #expect(scan.failures == 0)
    }

    @Test(arguments: [1, 3, 12])
    func readsAsManyFoldersAtATimeAsAsked(width: Int) async {
        for number in 0..<20 {
            _ = try? await disk.tree.addFolder("Many \(number)", in: "documents")
        }
        _ = await scan(width: width)
        #expect(disk.mostAtOnce == width)
    }

    @Test func countsAFolderThatCannotBeReadAndGoesOn() async {
        disk.fail(["invoices"])
        let scan = await scan(width: 6)
        #expect(scan.failures == 1)
        #expect(scan.folders > 1)
    }

    @Test func tellsWhatIsNewAndWhatIsGoneSinceAnotherScan() async throws {
        let before = await scan(width: 6)
        let added = try await disk.tree.addFolder("Added elsewhere", in: "invoices")
        let after = await scan(width: 6)
        #expect(after.new(since: before) == [added.id])
        #expect(before.new(since: after) == [])
    }

    @Test func leavesOutWhatIsInAFolderNotReadBothTimes() async {
        disk.fail(["invoices"])
        let before = await scan(width: 6)
        disk.fail([])
        #expect(await scan(width: 6).new(since: before) == [])
    }

    @Test func givesTheMiddleAndTheSlowestReadings() {
        let scan = DriveScan(
            duration: .seconds(5), failures: 0, listings: [:],
            readings: [reading("a", 0, 3), reading("b", 0, 1), reading("c", 1, 9)])
        #expect(scan.medianReading == .seconds(3))
        #expect(scan.slowest(2).map(\.folder) == ["c", "a"])
        #expect(scan.readingInAll == .seconds(13))
    }

    @Test func saysWhenMostFoldersWereRead() {
        let quick = (0..<99).map { reading(FileItem.ID("\($0)"), 0, 1) }
        let scan = DriveScan(
            duration: .seconds(20), failures: 0, listings: [:],
            readings: [reading("slow", 0, 20)] + quick)
        #expect(scan.mostReadAfter == .seconds(1))
    }

    private func reading(_ folder: FileItem.ID, _ start: Int, _ time: Int) -> DriveScan.Reading {
        DriveScan.Reading(
            folder: folder, items: 0, start: .seconds(start), time: .seconds(time))
    }
}
