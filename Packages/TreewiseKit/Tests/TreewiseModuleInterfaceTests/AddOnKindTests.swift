import Foundation
import Testing
import TreewiseCore
import TreewiseModuleInterface

/// One description for every add-on, with its kind and what that kind needs (ADR 0098).
@Suite struct AddOnKindTests {
    private static let names = AddOnDescription(
        id: "names", contentTypes: ["public.data"], neededContent: [],
        fields: [NameTemplate.Field(name: "text", kind: .text)], defaultTemplate: "{text}")

    @Test func anAddOnDescribedWithWhatNamesNeedProposesNames() {
        #expect(Self.names.proposesNames)
        #expect(Self.names.names.defaultTemplate == "{text}")
    }

    @Test func keepsItsKindOnTheTrip() throws {
        let decoded = try PropertyListDecoder().decode(
            AddOnDescription.self, from: PropertyListEncoder().encode(Self.names))
        #expect(decoded == Self.names)
    }
}
