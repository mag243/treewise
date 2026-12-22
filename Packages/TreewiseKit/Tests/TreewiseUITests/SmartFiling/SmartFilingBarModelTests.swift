import Foundation
import Testing
import TreewiseCore
import TreewiseFileSystem
import TreewiseModuleInterface
import TreewiseTestSupport

@testable import TreewiseUI

/// The bar that says where the selected files belong (ADR 0185, ADR 0188).
@MainActor
@Suite struct SmartFilingBarModelTests {
    private let harness: SmartFilingKeeperHarness
    private let bar: SmartFilingBarModel

    init() async throws {
        harness = try SmartFilingKeeperHarness()
        try harness.root.makeFile("Docs/2025/Salary/a.txt", contents: "Salary")
        try harness.root.makeFile("In/new.txt", contents: "Salary")
        try harness.root.makeFile("In/two.txt", contents: "Tax")
        try harness.root.makeFile("In/what.txt", contents: "unknown")
        await harness.learnFromDocs()
        bar = SmartFilingBarModel(keeper: harness.keeper) { items, destination in
            SmartFilingNaming(
                Dictionary(
                    uniqueKeysWithValues: items.map {
                        ($0.id, "\(destination.path.last ?? "") \($0.name)")
                    }))
        }
    }

    private func items(_ names: String...) async throws -> [FileItem] {
        var items: [FileItem] = []
        for name in names { items.append(try await harness.item("In/" + name)) }
        return items
    }

    private var entry: SmartFilingReviewModel.Entry? {
        if case .one(let entry) = bar.shown { entry } else { nil }
    }

    @Test func showsAProposalThatIsReady() async throws {
        await harness.watchInbox()
        bar.follow(try await items("new.txt"))
        await bar.settle()
        #expect(entry?.destination?.path == ["2025", "Salary"])
        #expect(entry?.name == "Salary new.txt")
        bar.follow(try await items("what.txt"))
        #expect(bar.shown == nil, "Treewise does not speak of what it does not know")
        bar.follow([])
        #expect(bar.shown == nil)
    }

    @Test func outsideAWatchedFolderItWaitsToBeAsked() async throws {
        let item = try await items("new.txt")
        bar.follow(item)
        #expect(bar.shown == nil)
        bar.ask(about: item)
        await bar.settle()
        #expect(entry?.destination != nil)
        bar.follow(item)
        #expect(entry != nil, "it stays while the file is selected")
        bar.follow(try await items("two.txt"))
        #expect(bar.shown == nil)
    }

    @Test func askedItSaysWhenItDoesNotKnow() async throws {
        bar.ask(about: try await items("what.txt"))
        await bar.settle()
        #expect(entry?.proposal.sureness == .ofNone)
        #expect(entry?.destination == nil)
    }

    @Test func askedAboutAFileWhereItBelongsItSaysSo() async throws {
        bar.ask(about: [try await harness.item("Docs/2025/Salary/a.txt")])
        await bar.settle()
        guard case .inPlace = bar.shown else {
            Issue.record("it proposes to move a file that is in place")
            return
        }
    }

    @Test func severalFilesShowTogether() async throws {
        await harness.watchInbox()
        bar.follow(try await items("new.txt", "two.txt", "what.txt"))
        await bar.settle()
        guard case .several = bar.shown else {
            Issue.record("it does not show several files")
            return
        }
        #expect(bar.review?.folders.count == 2)
        #expect(bar.review?.filed.count == 2)
    }

    @Test func dismissedItStaysAway() async throws {
        await harness.watchInbox()
        let item = try await items("new.txt")
        bar.follow(item)
        await bar.settle()
        await bar.dismiss()
        #expect(bar.shown == nil)
        bar.follow(item)
        await bar.settle()
        #expect(bar.shown == nil)
    }

    @Test func aFolderOrAFilterOfNothingCannotBeAsked() async throws {
        let folder = try await harness.item("In")
        #expect(!harness.keeper.canAsk(about: [folder]))
        #expect(!harness.keeper.canAsk(about: []))
        #expect(harness.keeper.canAsk(about: try await items("new.txt")))
        harness.isOn = false
        await harness.keeper.refresh()
        #expect(!harness.keeper.canAsk(about: try await items("new.txt")))
    }

    @Test func aProblemIsSaid() async throws {
        harness.host.smartFiling.setAdvice { _ in nil }
        bar.ask(about: try await items("new.txt"))
        await bar.settle()
        guard case .failed(.mayNotWork) = bar.shown else {
            Issue.record("it hides that the add-on may not work")
            return
        }
    }

    @Test func anotherFolderChosenGivesItsName() async throws {
        bar.ask(about: try await items("new.txt"))
        await bar.settle()
        let tax = SmartFilingDestination(chosen: FileItem.ID(harness.docs.rawValue + "/2025/Tax"))
        await bar.choose(tax)
        #expect(entry?.destination == tax)
        bar.keepName()
        #expect(entry?.name == "new.txt")
        #expect(bar.review?.moves.first?.name == "new.txt")
    }
}
