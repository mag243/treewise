import Foundation
import Testing
import TreewiseCore
import TreewiseFileSystem
import TreewiseModuleInterface
import TreewiseTestSupport

@testable import TreewiseUI

/// The folders Treewise learns from, kept up to date in the background (ADR 0189).
@MainActor
@Suite struct SmartFilingKeeperLearningTests {
    private let harness: SmartFilingKeeperHarness
    private var keeper: SmartFilingKeeper { harness.keeper }

    init() throws {
        harness = try SmartFilingKeeperHarness()
        try harness.root.makeFile("Docs/2025/Salary/a.txt", contents: "Salary")
    }

    @Test func readsAFolderPointedAt() async throws {
        await harness.learnFromDocs()
        let learned = try #require(keeper.learned.first)
        #expect(learned.status == .ready)
        #expect(learned.knowledge?.files.count == 1)
        #expect(learned.tree?.folders.isEmpty == false)
        #expect(learned.folder.source.device == "Mac")
    }

    @Test(arguments: [false, true])
    func withoutAnAddOnThatMayWorkItReadsNothing(isOn: Bool) async throws {
        harness.isOn = isOn
        harness.host.setLicenceState(.unlicensed, for: SmartFilingKeeperHarness.addOnID)
        await keeper.refresh()
        await keeper.learn(from: harness.docs, keeper.newSource)
        await keeper.settle()
        #expect(!keeper.isWorking)
        #expect(keeper.learned.isEmpty)
        #expect(harness.host.smartFiling.requests.isEmpty)
    }

    /// Turning the add-on off is no reason to read everything again later (ADR 0187).
    @Test func turningTheAddOnOffKeepsWhatWasLearned() async throws {
        await harness.learnFromDocs()
        harness.isOn = false
        await keeper.refresh()
        #expect(keeper.learned.isEmpty)
        harness.isOn = true
        await keeper.refresh()
        await keeper.settle()
        #expect(keeper.learned.first?.status == .ready)
        #expect(harness.host.smartFiling.requests.count == 1)
    }

    /// A folder whose last lesson ends as filing is turned off was not taken off the list.
    @Test func turningTheAddOnOffWhileReadingForgetsNothing() async throws {
        await harness.learnFromDocs()
        let id = try #require(keeper.learned.first?.id)
        try harness.root.makeFile("Docs/2025/Tax/b.txt", contents: "Tax")
        let stopped = DispatchSemaphore(value: 0)
        harness.host.smartFiling.setLearned { _ in
            _ = stopped.wait(timeout: .now() + 10)
            return SmartFilingLearned(memory: SmartFilingMemory(data: Data()), report: nil)
        }
        keeper.readAgain(id)
        let learning = keeper.learning
        #expect(await eventuallyOnDisk { harness.host.smartFiling.lessons.count == 2 })
        keeper.stop()
        stopped.signal()
        await learning?.value
        let kept = await harness.store.knowledge(
            ofFolder: id, by: SmartFilingAddOn(id: SmartFilingKeeperHarness.addOnID, version: 1))
        #expect(kept != nil)
    }

    @Test func aFolderTakenOffTheListIsForgottenAtOnce() async throws {
        await harness.learnFromDocs()
        let id = try #require(keeper.learned.first?.id)
        await keeper.forget(id)
        #expect(keeper.learned.isEmpty)
        let kept = await harness.store.knowledge(
            ofFolder: id, by: SmartFilingAddOn(id: SmartFilingKeeperHarness.addOnID, version: 1))
        #expect(kept == nil)
    }

    @Test func readsANewDocumentWhenTheFolderChanges() async throws {
        await harness.learnFromDocs()
        try harness.root.makeFile("Docs/2025/Tax/b.txt", contents: "Tax")
        harness.changes.report(below: harness.docs.rawValue)
        await harness.wait { keeper.learned.first?.knowledge?.files.count == 2 }
        #expect(keeper.learned.first?.knowledge?.files.count == 2)
        #expect(harness.host.smartFiling.requests.count == 2)
    }

    @Test func aFolderOfCopiesIsLeftOutAndForgotten() async throws {
        try harness.root.makeFolder("Docs/Accountant")
        try harness.root.makeFile("Docs/Accountant/a.txt", contents: "Salary")
        harness.host.smartFiling.setLearned { _ in
            SmartFilingLearned(
                memory: SmartFilingMemory(data: Data()),
                report: SmartFilingReport(folders: [], mixups: [], copies: [["Accountant"]]))
        }
        await harness.learnFromDocs()
        let learned = try #require(keeper.learned.first)
        #expect(learned.knowledge?.files.values.map(\.folders) == [["2025", "Salary"]])
        #expect(learned.folder.source != keeper.newSource)
    }

    @Test func aFolderRenamedWhileTreewiseWasClosedIsFound() async throws {
        await harness.learnFromDocs()
        try FileManager.default.moveItem(
            at: harness.root.url("Docs"), to: harness.root.url("Archive"))
        let later = harness.makeKeeper()
        await later.refresh()
        await later.settle()
        let learned = try #require(later.learned.first)
        #expect((learned.folder.path as NSString).lastPathComponent == "Archive")
        #expect(learned.status == .ready)
        #expect(harness.host.smartFiling.requests.count == 1, "nothing is read again")
    }

    /// A folder pointed at that goes to the Trash and comes back with Undo keeps what was
    /// learned of it: only taking it off the list forgets it (ADR 0187).
    @Test func aFolderInTheTrashAndBackKeepsWhatWasLearned() async throws {
        await harness.learnFromDocs()
        let id = try #require(keeper.learned.first?.id)
        try harness.root.makeFolder("Trash")
        try FileManager.default.moveItem(
            at: harness.root.url("Docs"), to: harness.root.url("Trash/Docs"))
        await keeper.refresh()
        await keeper.settle()
        try FileManager.default.moveItem(
            at: harness.root.url("Trash/Docs"), to: harness.root.url("Docs"))
        await keeper.refresh()
        await keeper.settle()
        let kept = await harness.store.knowledge(
            ofFolder: id, by: SmartFilingAddOn(id: SmartFilingKeeperHarness.addOnID, version: 1))
        #expect(kept != nil)
        #expect(keeper.learned.first?.status == .ready)
        #expect(harness.host.smartFiling.requests.count == 1, "nothing is read again")
    }

    @Test func aDriveThatIsBackIsReadAgain() async throws {
        await harness.learnFromDocs()
        let id = try #require(keeper.learned.first?.id)
        // Moved off without its bookmark following, as a drive that is taken away.
        let away = FileManager.default
        try away.setAttributes(
            [.posixPermissions: 0o000], ofItemAtPath: harness.docs.rawValue)
        keeper.readAgain(id)
        await keeper.settle()
        #expect(keeper.learned.first?.status == .failed(.folderUnreadable))
        #expect(keeper.learned.first?.knowledge?.files.count == 1, "nothing is forgotten")
        try away.setAttributes(
            [.posixPermissions: 0o755], ofItemAtPath: harness.docs.rawValue)
        await keeper.refresh()
        await keeper.settle()
        #expect(keeper.learned.first?.status == .ready)
    }
}
