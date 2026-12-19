import Testing
import TreewiseCore

/// A kind of document has one right word: the one the folder's pattern writes for it. A name
/// that names the kind otherwise gets it written so, and the user can keep their own word in
/// the pattern instead (ADR 0171).
@Suite struct NameTemplateKindRepairTests {
    private static let fields =
        [NameTemplate.Field(name: "text", kind: .text)] + NameTemplate.Field.suppliedByTreewise

    private func template(_ text: String) throws -> NameTemplate {
        try NameTemplate.parse(text, fields: Self.fields).get()
    }

    private func written(_ name: String, pattern: String = "{text} - {kind:@nl}") throws
        -> String?
    {
        try template(pattern).kindWrittenRight(name)
    }

    @Test(arguments: ["Nota", "Invoice", "Rechnung", "factuur", "FACTUUR", "Factur"])
    func writesTheKindAsThePatternDoes(word: String) throws {
        #expect(try written("Acme - \(word)") == "Acme - Factuur")
    }

    @Test func writesTheUsersOwnWord() throws {
        #expect(
            try written("Acme - Factuur", pattern: "{text} - {kind:Nota|Offerte}") == "Acme - Nota")
    }

    @Test func writesTheFirstWordOfAKindOfTwoWords() throws {
        #expect(
            try written("Acme - Tax return", pattern: "{text} - {kind:@en}")
                == "Acme - Assessment")
    }

    @Test func leavesAKindTheUsersWordsDoNotNameAlone() throws {
        #expect(try written("Acme - Aanslag", pattern: "{text} - {kind:Nota|Offerte}") == nil)
    }

    @Test func leavesAWordThatNamesNoKindAlone() throws {
        #expect(try written("Acme - Herinnering") == nil)
    }

    @Test(arguments: ["Agreement", "Overeenkomst", "Vertrag", "contract", "Contrct"])
    func writesAContractAsThePatternDoes(word: String) throws {
        #expect(try written("Acme - \(word)") == "Acme - Contract")
    }

    /// A word of its own a typo away from a kind's word is no kind written wrongly.
    @Test(arguments: ["Contact", "Contrast", "Vortrag"])
    func leavesAWordOfItsOwnAlone(word: String) throws {
        #expect(try written("Acme - \(word)") == nil)
        #expect(try template("{text} - {kind:@nl}").kindWord(in: "Acme - \(word)") == nil)
        #expect(try template("{text} - {kind}").keeping(kindWord: word, language: "nl") == nil)
    }

    @Test func leavesTheRightWordAlone() throws {
        #expect(try written("Acme - Factuur") == nil)
    }

    @Test func findsTheWordTheNameNamesTheKindWith() throws {
        #expect(try template("{text} - {kind:@nl}").kindWord(in: "Acme - nota") == "nota")
    }

    // MARK: - The folder's language

    @Test func aPlainKindWritesTheLanguageItIsGiven() throws {
        let plain = try template("{text} - {kind}")
        let values: [String: NameTemplate.Value] = [
            "kind": .text(DocumentKind.invoice.rawValue), "text": .text("Acme"),
        ]
        #expect(plain.writingKinds(in: "nl").name(from: values) == "Acme - Factuur")
        #expect(plain.writingKinds(in: "en").name(from: values) == "Acme - Invoice")
    }

    @Test func aKindWithItsOwnLanguageKeepsIt() throws {
        let english = try template("{text} - {kind:@en}")
        #expect(
            english.writingKinds(in: "nl").name(from: [
                "kind": .text(DocumentKind.invoice.rawValue), "text": .text("Acme"),
            ]) == "Acme - Invoice")
    }

    @Test func theFolderIsInTheLanguageMostOfItsKindWordsAreIn() {
        let names = ["2026 Acme - Factuur.pdf", "2026 Acme - Nota.pdf", "2026 Acme - Invoice.pdf"]
        #expect(DocumentKind.language(ofNames: names) == "nl")
    }

    @Test func aFolderWithoutKindWordsHasNoLanguage() {
        #expect(DocumentKind.language(ofNames: ["2026 Acme - Rapport.pdf"]) == nil)
    }

    // MARK: - Keeping one's own word

    @Test func keepingAWordWritesEveryKindIntoAPlainKind() throws {
        #expect(
            try template("{text} - {kind}").keeping(kindWord: "Nota", language: "nl")
                == "{text} - {kind:Nota|Offerte|Aanslag|Brief|Contract}")
    }

    @Test func keepingAWordKeepsTheLanguageOfTheOtherKinds() throws {
        #expect(
            try template("{text} - {kind:@en}").keeping(kindWord: "Nota", language: "nl")
                == "{text} - {kind:Nota|Quote|Assessment|Letter|Contract}")
    }

    @Test func keepingAWordReplacesTheUsersWordForItsKind() throws {
        #expect(
            try template("{text} - {kind:Factuur|Offerte}").keeping(
                kindWord: "Nota", language: "nl") == "{text} - {kind:Nota|Offerte}")
    }

    @Test func keepingAWordAddsAKindTheUsersWordsLeftOut() throws {
        #expect(
            try template("{text} - {kind:Factuur|Offerte}").keeping(
                kindWord: "Brief", language: "nl") == "{text} - {kind:Factuur|Offerte|Brief}")
    }

    @Test func keepingAWordChangesEveryKindField() throws {
        let kind = "{kind:Nota|Offerte|Aanslag|Brief|Contract}"
        #expect(
            try template("{kind} {text} - {kind}").keeping(kindWord: "Nota", language: "nl")
                == "\(kind) {text} - \(kind)")
    }

    @Test func keepingAWordThatNamesNoKindChangesNothing() throws {
        #expect(
            try template("{text} - {kind}").keeping(kindWord: "Herinnering", language: "nl") == nil)
    }
}
