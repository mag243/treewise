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
        #expect(scan.readTimes.count == scan.folders)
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

    @Test func givesTheMiddleAndTheSlowestReading() {
        let scan = DriveScan(
            duration: .seconds(5), failures: 0, listings: [:],
            readTimes: [.seconds(3), .seconds(1), .seconds(9)])
        #expect(scan.medianReading == .seconds(3))
        #expect(scan.slowestReading == .seconds(9))
        #expect(scan.readingInAll == .seconds(13))
    }
}
