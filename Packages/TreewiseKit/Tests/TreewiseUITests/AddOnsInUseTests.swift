import Testing
import TreewiseCore
import TreewiseModuleInterface
import TreewiseUI

/// Which add-ons for names are on across the app (ADR 0159).
@Suite struct AddOnsInUseTests {
    private static let free = AddOnDescription(
        id: AddOnDescription.defaultModuleID, contentTypes: ["public.item"], neededContent: [],
        fields: [], defaultTemplate: "{text}", isFree: true)
    private static let replacing = AddOnDescription(
        id: "replacing", contentTypes: ["public.item"], neededContent: [.text], fields: [],
        defaultTemplate: "{text}", replaces: [AddOnDescription.defaultModuleID])

    /// An add-on for filing is none for names: not on, not off, without a card among them
    /// and never the last that works (ADR 0189).
    @Test func anAddOnForSmartFilingIsNoneForNames() async {
        let smartFiling = AddOnDescription(
            id: "smartFiling",
            kind: .smartFiling(
                SmartFilingCapabilities(
                    contentTypes: [], neededContent: [.text, .pictureText], contentPages: 3,
                    version: 1)))
        let all = [smartFiling, Self.free]
        let preferences = AddOnPreferences()
        let split = AddOnsInUse.split(all, mayWork: { _ in true }, preferences: preferences)
        #expect(split.on.map(\.id) == [Self.free.id])
        #expect(split.off.isEmpty)
        let cards = AddOnsInUse.cards(all, mayWork: { _ in true }, preferences: preferences)
        #expect(cards.map(\.id) == [Self.free.id])
        let working = AddOnsInUse.working(all, mayWork: { _ in true }, preferences: preferences)
        #expect(working == [Self.free.id])
    }

    @Test func anAddOnThatMayWorkTakesTheReplacedOnesPlace() {
        let split = AddOnsInUse.split(
            [Self.free, Self.replacing], mayWork: { _ in true }, preferences: AddOnPreferences())
        #expect(split.on.map(\.id) == [Self.replacing.id])
        #expect(split.off.isEmpty)
    }

    /// Turning it off loses nothing the free add-on does (ADR 0161).
    @Test func anAddOnTurnedOffLeavesTheOneItReplacesOn() {
        var preferences = AddOnPreferences()
        preferences.setOn(
            Self.replacing.id, on: false, catalog: [Self.free.id, Self.replacing.id])
        let split = AddOnsInUse.split(
            [Self.free, Self.replacing], mayWork: { _ in true }, preferences: preferences)
        #expect(split.on.map(\.id) == [Self.free.id])
        #expect(split.off.map(\.id) == [Self.replacing.id])
    }

    /// Settings shows one turned off beside the one it replaces, so its switch can turn it
    /// on again (ADR 0161).
    @Test func settingsShowsAnAddOnTurnedOffBesideTheOneItReplaces() {
        var preferences = AddOnPreferences()
        preferences.setOn(
            Self.replacing.id, on: false, catalog: [Self.free.id, Self.replacing.id])
        let cards = AddOnsInUse.cards(
            [Self.free, Self.replacing], mayWork: { _ in true }, preferences: preferences)
        #expect(cards.map(\.id) == [Self.free.id, Self.replacing.id])
    }

    @Test func settingsShowsNoAddOnThatOneOnReplaces() {
        let cards = AddOnsInUse.cards(
            [Self.free, Self.replacing], mayWork: { _ in true }, preferences: AddOnPreferences())
        #expect(cards.map(\.id) == [Self.replacing.id])
    }

    @Test func settingsShowsAnAddOnThatMayNotWorkBesideTheOneItReplaces() {
        let cards = AddOnsInUse.cards(
            [Self.free, Self.replacing], mayWork: { $0 != Self.replacing.id },
            preferences: AddOnPreferences())
        #expect(cards.map(\.id) == [Self.free.id, Self.replacing.id])
    }

    /// One that is on replaces the free add-on, which still works when it is turned off,
    /// so neither is the last that works and its switch can turn it off (ADR 0161).
    @Test func theAddOnAReplacingOneReplacesStillCountsAsWorking() {
        let working = AddOnsInUse.working(
            [Self.free, Self.replacing], mayWork: { _ in true }, preferences: AddOnPreferences())
        #expect(working == [Self.free.id, Self.replacing.id])
    }

    @Test func oneThatMayNotWorkDoesNotCountAsWorking() {
        let working = AddOnsInUse.working(
            [Self.free, Self.replacing], mayWork: { $0 != Self.replacing.id },
            preferences: AddOnPreferences())
        #expect(working == [Self.free.id])
    }
}
