import Foundation
import Testing
import TreewiseCore

/// `{kind}`: the kind of document, in Treewise's words or the user's own (ADR 0159).
@Suite struct NameTemplateKindTests {
    private static let fields =
        [
            NameTemplate.Field(name: "date", kind: .date),
            NameTemplate.Field(name: "text", kind: .text),
        ]
        + NameTemplate.Field.suppliedByTreewise

    private func template(_ text: String) throws -> NameTemplate {
        try NameTemplate.parse(text, fields: Self.fields).get()
    }

    private func problem(_ text: String) -> NameTemplate.Problem? {
        if case .failure(let problem) = NameTemplate.parse(text, fields: Self.fields) {
            return problem
        }
        return nil
    }

    private func name(_ pattern: String, _ kind: DocumentKind) throws -> String? {
        try template(pattern).name(from: ["kind": .text(kind.rawValue), "text": .text("x")])
    }

    // MARK: - Treewise's words

    @Test(arguments: [
        ("nl", DocumentKind.invoice, "Factuur"), ("en", .invoice, "Invoice"),
        ("de", .invoice, "Rechnung"), ("nl", .quote, "Offerte"), ("nl", .tax, "Aanslag"),
        ("nl", .letter, "Brief"), ("de", .letter, "Schreiben"),
        ("nl", .contract, "Contract"), ("de", .contract, "Vertrag"),
    ])
    func writesTheKindInALanguage(_ language: String, _ kind: DocumentKind, _ word: String)
        throws
    {
        #expect(try name("{kind:@\(language)} {text}", kind) == "\(word) x")
    }

    @Test func refusesALanguageItDoesNotSpeak() {
        #expect(problem("{kind:@fr}") == .invalidFormat)
    }

    // MARK: - The user's words

    @Test func readsTheUsersWordsAsOneField() {
        #expect(problem("{kind:Nota|Prijsopgave|Brief}") == nil)
    }

    @Test(arguments: [
        (DocumentKind.invoice, "Nota"), (.quote, "Prijsopgave"), (.letter, "Brief"),
    ])
    func writesTheUsersWordForTheKind(_ kind: DocumentKind, _ word: String) throws {
        #expect(try name("{kind:Nota|Prijsopgave|Brief} {text}", kind) == "\(word) x")
    }

    /// The user's word stays as written, typo and all; the typo is only allowed in matching.
    @Test func keepsTheUsersWordAsWritten() throws {
        #expect(try name("{kind:factuurr|offerte} {text}", .invoice) == "factuurr x")
    }

    @Test func leavesAGapWhenNoneOfTheUsersWordsIsTheKind() throws {
        #expect(try name("{kind:Nota|Prijsopgave} {text}", .tax) == "▮ x")
    }

    @Test func namesTheWordsItDoesNotKnow() throws {
        #expect(try template("{kind:Fct|Offerte|Brief}").unknownKindWords == ["Fct"])
        #expect(try template("{kind:Nota|Offerte}").unknownKindWords.isEmpty)
        #expect(try template("{kind}").unknownKindWords.isEmpty)
    }

    // MARK: - Recognizing

    @Test func recognizesANameWithAKindInAnyLanguage() throws {
        let pattern = try template("{date:yyyy.MM.dd} {text} - {kind}")
        #expect(pattern.matches("2026.02.28 Acme - Factuur"))
        #expect(pattern.matches("2026.02.28 Acme - Rechnung"))
        #expect(!pattern.matches("2026.02.28 Acme - Something"))
    }

    @Test func recognizesANameWithTheUsersWords() throws {
        let pattern = try template("{date:yyyy.MM.dd} {text} - {kind:Nota|Brief}")
        #expect(pattern.matches("2026.02.28 Acme - Nota"))
        #expect(!pattern.matches("2026.02.28 Acme - Factuur"))
    }

    // MARK: - The words

    @Test(arguments: [
        ("Rechnung", DocumentKind.invoice), ("Ofwerte", .quote), ("FACTUUR", .invoice),
        ("Steuerbescheid", .tax),
    ])
    func findsTheKindOfAWord(_ word: String, _ kind: DocumentKind) {
        #expect(DocumentKind(word: word) == kind)
    }

    @Test func knowsNoKindForAWordItDoesNotKnow() {
        #expect(DocumentKind(word: "Fct") == nil)
    }
}
