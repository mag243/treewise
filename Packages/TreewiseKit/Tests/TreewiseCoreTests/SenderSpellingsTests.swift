import Testing
import TreewiseCore

/// The right spelling of a sender, which a new name is written with too (ADR 0171). Every
/// name here is made up.
@Suite struct SenderSpellingsTests {
    @Test func aValueWrittenOtherwiseGetsTheRightSpelling() {
        let spellings = SenderSpellings(documents: ["Kleine Bakker", "Kleine Bakker"])
        #expect(spellings.rightSpelling(of: "KLEINE BAKKER") == "Kleine Bakker")
        #expect(spellings.rightSpelling(of: "Kleine-Bakker") == "Kleine Bakker")
    }

    @Test func aValueWrittenRightKeepsItsSpelling() {
        #expect(
            SenderSpellings(documents: ["Kleine Bakker"]).rightSpelling(of: "Kleine Bakker") == nil)
    }

    @Test func aSpellingWithItsWordsRunTogetherChangesNoValue() {
        #expect(SenderSpellings(documents: ["Ablumen"]).rightSpelling(of: "Ab Lumen") == nil)
    }

    @Test func aSpellingInCapitalsChangesNoValue() {
        #expect(
            SenderSpellings(documents: ["KLEINE BAKKER"]).rightSpelling(of: "Kleine Bakker") == nil)
    }

    @Test func theUsersSenderNameIsTheRightSpelling() {
        let spellings = SenderSpellings(
            kept: [.init(inDocument: "Kleine Bakker B.V.", inNames: "kleine bakker")],
            documents: ["Kleine Bakker"])
        #expect(spellings.rightSpelling(of: "Kleine Bakker") == "kleine bakker")
    }

    @Test func theUsersSenderNameWithItsWordsRunTogetherJoinsAValuesWords() {
        let spellings = SenderSpellings(
            kept: [.init(inDocument: "Kleine Bakker", inNames: "Kleine-Bakker")])
        #expect(spellings.rightSpelling(of: "Kleine Bakker") == "Kleine-Bakker")
    }

    @Test func spellingsOfOneSenderDifferOnlyInCasePunctuationAndLegalForm() {
        #expect(SenderSpellings.sameSender("Kleine-Bakker B.V.", "kleine bakker"))
        #expect(!SenderSpellings.sameSender("Kleine Bakker", "Kleine Bakkerij"))
    }
}
