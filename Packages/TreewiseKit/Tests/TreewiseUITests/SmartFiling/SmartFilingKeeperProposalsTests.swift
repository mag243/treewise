import Foundation
import Testing
import TreewiseCore
import TreewiseFileSystem
import TreewiseModuleInterface
import TreewiseTestSupport

@testable import TreewiseUI

/// What Treewise proposes unasked in the folders it watches, and for a file the user asks
/// about (ADR 0185, ADR 0186).
@MainActor
@Suite struct SmartFilingKeeperProposalsTests {
    private let harness: SmartFilingKeeperHarness
    private var keeper: SmartFilingKeeper { harness.keeper }
    private var root: TempDirectory { harness.root }

    init() async throws {
        harness = try SmartFilingKeeperHarness()
        try harness.root.makeFile("Docs/2025/Salary/a.txt", contents: "Salary")
        await harness.learnFromDocs()
    }

    private func proposedNames() -> [String] {
        keeper.proposals.values.map(\.item.name).sorted()
    }

    @Test func proposesForTheFilesOfAWatchedFolder() async throws {
        try root.makeFile("In/new.txt", contents: "Salary")
        try root.makeFile("In/what.txt", contents: "unknown")
        try root.makeFile("In/photo.jpg", contents: "Salary")
        await harness.watchInbox()
        #expect(proposedNames() == ["new.txt"])
        #expect(
            keeper.proposals.values.first?.only?.folder.rawValue
                == root.url("Docs/2025/Salary").path)
        #expect(keeper.readyCount(in: harness.inbox) == 1)
        #expect(keeper.readyCount(in: harness.docs) == 0)
    }

    @Test(arguments: [true, false])
    func oneOfThreeIsProposedWhereTheFolderAsksIt(asks: Bool) async throws {
        try root.makeFile("In/new.txt", contents: "Salary Tax")
        await harness.watchInbox { $0.proposesOneOfThree = asks }
        #expect(proposedNames() == (asks ? ["new.txt"] : []))
    }

    @Test func filesThatWereThereAreLeftAloneUnlessAsked() async throws {
        try root.makeFile("In/old.txt", contents: "Salary")
        let later = Date(timeIntervalSinceNow: 3_600)
        await harness.watchInbox {
            $0 = WatchedFolder(path: $0.path, since: later)
        }
        #expect(proposedNames().isEmpty)
        let asked = try await keeper.proposal(for: try await harness.item("In/old.txt"))
        #expect(asked.only != nil, "a file the user asks about has no age")
    }

    @Test func aFileDismissedStaysDismissed() async throws {
        try root.makeFile("In/new.txt", contents: "Salary")
        await harness.watchInbox()
        await keeper.dismiss(try await harness.item("In/new.txt"))
        #expect(proposedNames().isEmpty)
        let later = harness.makeKeeper()
        await later.refresh()
        await later.settle()
        #expect(later.proposals.isEmpty)
    }

    @Test func aNewFileIsProposedOnceItIsThere() async throws {
        await harness.watchInbox()
        try root.makeFile("In/new.txt", contents: "Tax")
        harness.changes.report(below: harness.inbox.rawValue)
        await harness.wait { !keeper.proposals.isEmpty }
        #expect(proposedNames() == ["new.txt"])
    }

    @Test func aFileWhereItBelongsIsLeftAlone() async throws {
        await harness.watchInbox {
            var folder = WatchedFolder(
                path: root.url("Docs/2025/Salary").path, since: $0.since)
            folder.includesFilesThere = true
            $0 = folder
        }
        #expect(proposedNames().isEmpty)
    }

    @Test func eachFileIsReadOnce() async throws {
        try root.makeFile("In/new.txt", contents: "Salary")
        await harness.watchInbox()
        let before = harness.host.smartFiling.requests.count
        _ = try await keeper.proposal(for: try await harness.item("In/new.txt"))
        keeper.look()
        await keeper.settle()
        #expect(harness.host.smartFiling.requests.count == before)
    }

    @Test func aFileThatSaysNothingHasNoProposal() async throws {
        try root.makeFile("In/empty.txt", contents: "")
        let asked = try await keeper.proposal(for: try await harness.item("In/empty.txt"))
        #expect(asked.sureness == .ofNone)
        #expect(asked.destinations.isEmpty)
        #expect(harness.host.smartFiling.questions.isEmpty)
    }

    @Test func aFolderNotWatchedAnyMoreHasNoProposals() async throws {
        try root.makeFile("In/new.txt", contents: "Salary")
        await harness.watchInbox()
        await keeper.stopWatching(try #require(keeper.watched.first).id)
        await keeper.settle()
        #expect(keeper.proposals.isEmpty)
    }

    @Test func aFileTheAddOnFailsOnLeavesTheOthersTheirProposals() async throws {
        try root.makeFile("In/bad.txt", contents: "Tax")
        try root.makeFile("In/new.txt", contents: "Salary")
        harness.host.smartFiling.setAdviceError { question in
            question.record.data == Data("Tax".utf8) ? .moduleFailed : nil
        }
        await harness.watchInbox()
        #expect(proposedNames() == ["new.txt"])
    }

    @Test func aFileTheAddOnFailsOnOnceKeepsItsProposal() async throws {
        try root.makeFile("In/new.txt", contents: "Salary")
        await harness.watchInbox()
        harness.host.smartFiling.setAdviceError { _ in .timedOut }
        keeper.look()
        await keeper.settle()
        #expect(proposedNames() == ["new.txt"])
    }

    @Test func aFileDismissedDuringALookStaysDismissed() async throws {
        try root.makeFile("In/new.txt", contents: "Salary")
        await harness.watchInbox()
        try root.makeFile("In/later.txt", contents: "Tax")
        await harness.gate.close()
        keeper.look()
        await harness.gate.untilHolding()
        await keeper.dismiss(try await harness.item("In/new.txt"))
        await harness.gate.open()
        await keeper.settle()
        #expect(proposedNames() == ["later.txt"])
    }

    /// A folder on a drive that was not attached is followed again once the drive is back.
    @Test func aWatchedFolderThatCameBackIsFollowed() async throws {
        await harness.watchInbox()
        harness.changes.end(below: harness.inbox.rawValue)
        await harness.wait { keeper.watching.isEmpty }
        await keeper.refresh()
        await keeper.settle()
        try root.makeFile("In/new.txt", contents: "Tax")
        harness.changes.report(below: harness.inbox.rawValue)
        await harness.wait { !keeper.proposals.isEmpty }
        #expect(proposedNames() == ["new.txt"])
    }
}
