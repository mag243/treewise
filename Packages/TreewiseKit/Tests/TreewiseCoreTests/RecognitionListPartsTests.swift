import Foundation
import Testing
import TreewiseCore

/// The Recognition list as parts: each field's words, each kind's and the senders a part of
/// one element, merged on their own (ADR 0144, ADR 0159).
@Suite struct RecognitionListPartsTests {
    private func list() -> RecognitionList {
        var list = RecognitionList()
        list.add("Fact.nr.", to: .number)
        list.add("Ref", to: .number)
        list.add("Omschrijving", to: .subject)
        list.add("Kassabon", to: DocumentKind.invoice)
        list.addSender(inDocument: "Acme Kabeltechniek B.V.", inNames: "Acme")
        return list
    }

    @Test func readsBackFromItsParts() {
        #expect(RecognitionList(syncElements: list().syncElements) == list())
    }

    @Test func eachFieldAndKindIsAPartOfItsOwn() {
        let parts = list().syncElements[.recognitionList] ?? [:]
        #expect(parts["field.number"] == .array([.string("Fact.nr."), .string("Ref")]))
        #expect(parts["kind.invoice"] == .array([.string("Kassabon")]))
        #expect(parts["field.date"] == .array([]))
    }

    @Test func noElementsGiveAnEmptyList() {
        #expect(RecognitionList(syncElements: [:]).isEmpty)
    }

    /// A part another device damaged stays as this device has it.
    @Test func aDamagedPartKeepsThisDevicesWords() {
        var elements = list().syncElements
        elements[.recognitionList]?["field.number"] = .number(7)
        let back = RecognitionList(syncElements: elements, keeping: list())
        #expect(back.words(for: .number) == ["Fact.nr.", "Ref"])
    }

    @Test func survivesBeingWrittenAsAnElement() throws {
        let element = SyncElement.recognitionList
        let back = try JSONDecoder().decode(SyncElement.self, from: JSONEncoder().encode(element))
        #expect(back == element)
    }
}
