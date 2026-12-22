import Foundation
import Testing
import TreewiseCore
import TreewiseModuleInterface
import TreewiseTestSupport
import TreewiseUI

/// The one notice that an add-on reads the text of documents (ADR 0161).
@MainActor
@Suite struct ContentsNoticeTests {
    private static let free = AddOnDescription(
        id: AddOnDescription.defaultModuleID, contentTypes: ["public.item"], neededContent: [],
        fields: [.init(name: "text", kind: .text)], defaultTemplate: "{text}", isFree: true)
    private static let reader = AddOnDescription(
        id: "reader", contentTypes: ["com.adobe.pdf"], neededContent: [.text],
        fields: [.init(name: "sender", kind: .text)], defaultTemplate: "{sender}",
        replaces: [AddOnDescription.defaultModuleID])
    private static let namesOnly = AddOnDescription(
        id: "namesOnly", contentTypes: ["public.item"], neededContent: [],
        fields: [.init(name: "text", kind: .text)], defaultTemplate: "{text}")

    private let settings = BrowserSettings(store: MemorySettingsStore())

    private func host(
        _ modules: [AddOnDescription], reader state: ModuleLicenceState = .trial(daysLeft: 9)
    ) -> ScriptedModuleHost {
        let host = ScriptedModuleHost(modules: modules, answers: [:])
        host.setLicenceState(state, for: Self.reader.id)
        return host
    }

    private func due(_ host: ScriptedModuleHost) async -> ContentsNotice? {
        await ContentsNotice.due(host: host, licence: .none, settings: settings)
    }

    /// Smart Filing says what it reads where a folder is pointed at (ADR 0187), and warms no
    /// model by being there.
    @Test func isNotDueForAnAddOnForSmartFiling() async {
        let smartFiling = AddOnDescription(
            id: "smartFiling",
            kind: .smartFiling(
                SmartFilingCapabilities(
                    contentTypes: [], neededContent: [.text, .pictureText], contentPages: 3,
                    version: 1)))
        #expect(await due(host([Self.free, smartFiling])) == nil)
    }

    @Test func isDueForAnAddOnThatReadsContentsAndMayWork() async {
        let notice = await due(host([Self.free, Self.reader]))
        #expect(notice?.addOn.id == Self.reader.id)
    }

    @Test func isNotDueForAddOnsThatReadOnlyNames() async {
        #expect(await due(host([Self.free, Self.namesOnly])) == nil)
    }

    @Test func isNotDueWhileTheAddOnMayNotWork() async {
        #expect(await due(host([Self.free, Self.reader], reader: .notTried)) == nil)
    }

    @Test func isNotDueWhileTheAddOnIsTurnedOff() async {
        settings.addOns.setOn(
            Self.reader.id, on: false, catalog: [Self.free.id, Self.reader.id])
        #expect(await due(host([Self.free, Self.reader])) == nil)
    }

    @Test func keepOnLeavesTheAddOnOnAndIsNotDueAgain() async throws {
        let host = host([Self.free, Self.reader])
        let notice = try #require(await due(host))
        notice.keepOn(settings: settings)
        #expect(settings.addOns.isOn(Self.reader.id))
        #expect(await due(host) == nil)
    }

    @Test func turnOffTurnsTheAddOnOffEverywhereAndIsNotDueAgain() async throws {
        let host = host([Self.free, Self.reader])
        let notice = try #require(await due(host))
        notice.turnOff(settings: settings)
        #expect(!settings.addOns.isOn(Self.reader.id))
        settings.addOns.setOn(Self.reader.id, on: true, catalog: [Self.free.id, Self.reader.id])
        #expect(await due(host) == nil, "it does not come back after turning it on again")
    }

    @Test func thatItWasShownIsKeptOnThisMac() async throws {
        let store = MemorySettingsStore()
        let host = host([Self.free, Self.reader])
        let first = BrowserSettings(store: store)
        let notice = try #require(
            await ContentsNotice.due(host: host, licence: .none, settings: first))
        notice.keepOn(settings: first)
        let later = BrowserSettings(store: store)
        #expect(await ContentsNotice.due(host: host, licence: .none, settings: later) == nil)
    }

    /// Turn Off is the switch in Settings: turned on there again, the add-on makes the
    /// proposals again, without the notice.
    @Test func anAddOnTurnedOffCanBeTurnedOnAgain() async throws {
        let host = host([Self.free, Self.reader])
        let browser = await makeBrowser(fileSystem: ChangingFileSystem(), settings: settings)
        let notice = try #require(await due(host))
        notice.turnOff(settings: settings)
        settings.addOns.setOn(Self.reader.id, on: true, catalog: [Self.free.id, Self.reader.id])
        let review = try #require(
            await browser.makeNameReview(host: host, store: MemoryFolderSettings()))
        await review.start()
        #expect(review.modules.map(\.description.id) == [Self.reader.id])
        #expect(review.modules.first?.isOn == true)
        #expect(await due(host) == nil)
    }

    /// The overview asks before it reads, so a review made before the answer follows it.
    @Test func aReviewFollowsAnAddOnTurnedOffBeforeItStarts() async throws {
        let host = host([Self.free, Self.reader])
        let browser = await makeBrowser(fileSystem: ChangingFileSystem(), settings: settings)
        let review = try #require(
            await browser.makeNameReview(host: host, store: MemoryFolderSettings()))
        let notice = try #require(await due(host))
        notice.turnOff(settings: settings)
        await review.start()
        #expect(review.modules.map(\.description.id) == [Self.free.id])
        #expect(review.modules.first?.isOn == true, "File Name Patterns makes the proposals")
    }
}
