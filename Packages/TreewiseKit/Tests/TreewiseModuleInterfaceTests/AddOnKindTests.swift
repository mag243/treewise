import Foundation
import Testing
import TreewiseCore
import TreewiseModuleInterface

/// One description for every add-on, with its kind and what that kind needs (ADR 0098).
@Suite struct AddOnKindTests {
    private static let names = AddOnDescription(
        id: "names", contentTypes: ["public.data"], neededContent: [],
        fields: [NameTemplate.Field(name: "text", kind: .text)], defaultTemplate: "{text}")

    private static let filing = AddOnDescription(
        id: "smartFiling",
        kind: .filing(
            SmartFilingCapabilities(
                contentTypes: ["com.adobe.pdf"], neededContent: [.text], contentPages: 3,
                version: 1)))

    @Test func anAddOnDescribedWithWhatNamesNeedProposesNames() {
        #expect(Self.names.proposesNames)
        #expect(Self.names.names.defaultTemplate == "{text}")
    }

    @Test func keepsItsKindOnTheTrip() throws {
        for description in [Self.names, Self.filing] {
            let decoded = try PropertyListDecoder().decode(
                AddOnDescription.self, from: PropertyListEncoder().encode(description))
            #expect(decoded == description)
        }
    }

    @Test func anAddOnForSmartFilingHasNothingForNames() {
        #expect(!Self.filing.proposesNames)
        #expect(Self.filing.names == .none)
        #expect(Self.filing.filing?.contentPages == 3)
        #expect(Self.names.filing == nil)
    }

    @Test func onlyAnAddOnForNamesIsOfferedForNames() {
        let offered = AddOnDescription.offered(forNames: [Self.names, Self.filing])
        #expect(offered.map(\.id) == ["names"])
    }
}
