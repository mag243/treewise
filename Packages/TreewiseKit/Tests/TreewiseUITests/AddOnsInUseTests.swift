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
}
