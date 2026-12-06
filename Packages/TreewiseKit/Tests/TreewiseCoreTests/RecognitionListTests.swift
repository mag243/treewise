import Foundation
import Testing
import TreewiseCore

/// The user's words and sender names that the reading of documents looks for (ADR 0159).
@Suite struct RecognitionListTests {
    @Test func startsEmpty() {
        let list = RecognitionList()
        #expect(list.isEmpty)
        #expect(list.wordCount == 0)
        #expect(list.senderCount == 0)
    }

    @Test func keepsAWordForAField() {
        var list = RecognitionList()
        let added = list.add("Fact.nr.", to: .number)
        #expect(added)
        #expect(list.words(for: .number) == ["Fact.nr."])
        #expect(list.words(for: .subject).isEmpty)
        #expect(list.wordCount == 1)
    }

    @Test func trimsAWord() {
        var list = RecognitionList()
        list.add("  Ref \n", to: .number)
        #expect(list.words(for: .number) == ["Ref"])
    }

    @Test(arguments: ["", "   "])
    func keepsNoEmptyWord(word: String) {
        var list = RecognitionList()
        let added = list.add(word, to: .number)
        #expect(!added)
        #expect(list.isEmpty)
    }

    @Test func keepsAWordOnceWhateverItsCase() {
        var list = RecognitionList()
        list.add("Ref", to: .number)
        let added = list.add("ref", to: .number)
        #expect(!added)
        #expect(list.words(for: .number) == ["Ref"])
    }

    @Test func removesAWord() {
        var list = RecognitionList()
        list.add("Ref", to: .number)
        list.remove("Ref", from: .number)
        #expect(list.isEmpty)
    }

    @Test func keepsAWordForAKind() {
        var list = RecognitionList()
        let added = list.add("Kassabon", to: DocumentKind.invoice)
        #expect(added)
        #expect(list.words(for: DocumentKind.invoice) == ["Kassabon"])
        list.remove("Kassabon", from: DocumentKind.invoice)
        #expect(list.isEmpty)
    }

    @Test func keepsASenderName() {
        var list = RecognitionList()
        let added = list.addSender(inDocument: " Acme Kabeltechniek B.V. ", inNames: "Acme")
        #expect(added)
        #expect(list.senders == [.init(inDocument: "Acme Kabeltechniek B.V.", inNames: "Acme")])
        #expect(list.senderCount == 1)
    }

    /// Keeping one's own spelling sets the name of the document form (ADR 0171).
    @Test func settingASenderChangesTheNameOfItsDocumentForm() {
        var list = RecognitionList()
        list.setSender(inDocument: "Kleine Bakker", inNames: "Kleine Bakker")
        list.setSender(inDocument: "kleine bakker", inNames: "kleine bakker")
        list.setSender(inDocument: "Acme", inNames: " ")
        #expect(list.senders == [.init(inDocument: "Kleine Bakker", inNames: "kleine bakker")])
    }

    @Test func keepsASenderOnceAndNoHalfOne() {
        var list = RecognitionList()
        list.addSender(inDocument: "Acme B.V.", inNames: "Acme")
        let again = list.addSender(inDocument: "acme b.v.", inNames: "Other")
        #expect(!again)
        let half = list.addSender(inDocument: "Groot Glas", inNames: " ")
        #expect(!half)
        #expect(list.senderCount == 1)
        list.removeSender(inDocument: "Acme B.V.")
        #expect(list.isEmpty)
    }

    @Test func survivesEncoding() throws {
        var list = RecognitionList()
        list.add("Ref", to: .number)
        list.add("Kassabon", to: DocumentKind.invoice)
        list.addSender(inDocument: "Acme B.V.", inNames: "Acme")
        let decoded = try JSONDecoder().decode(
            RecognitionList.self, from: JSONEncoder().encode(list))
        #expect(decoded == list)
    }

    /// A list kept by a later version, with parts this one does not know, still reads.
    @Test func readsAListWithPartsItDoesNotKnow() throws {
        let json = #"{"words":{"number":[{"text":"Ref","learned":true}]},"later":1}"#
        let list = try JSONDecoder().decode(RecognitionList.self, from: Data(json.utf8))
        #expect(list.words(for: .number) == ["Ref"])
    }

    @Test func itsDigestChangesWithItsWordsOnly() {
        var list = RecognitionList()
        let empty = list.digest
        list.add("Ref", to: .number)
        #expect(list.digest != empty)
        var same = RecognitionList()
        same.add("Ref", to: .number)
        #expect(same.digest == list.digest)
    }
}
