import Testing

@testable import TreewiseCore

@Suite("Kinds of document")
struct DocumentKindTests {
    // MARK: - A contract's words

    @Test(arguments: [
        ("en", ["Contract", "Agreement"]), ("nl", ["Contract", "Overeenkomst"]),
        ("de", ["Vertrag", "Vereinbarung"]),
    ])
    func aContractHasItsWordsInEachLanguage(_ language: String, _ words: [String]) {
        #expect(DocumentKind.contract.words(in: language) == words)
    }

    @Test(arguments: ["Contract", "agreement", "Overeenkomst", "VERTRAG", "Vereinbarung"])
    func aContractsWordNamesIt(_ word: String) {
        #expect(DocumentKind.named(exactly: word) == .contract)
    }

    @Test func aWordOfTwoLanguagesIsAmongAKindsWordsOnce() {
        #expect(DocumentKind.contract.allWords.filter { $0 == "Contract" }.count == 1)
    }

    // MARK: - Typos and words of their own

    @Test(arguments: ["Contrct", "Contracts", "Agrement", "Overeenkomsten", "Vertrags"])
    func aContractsWordWithATypoNamesIt(_ word: String) {
        #expect(DocumentKind(word: word) == .contract)
    }

    @Test(arguments: [
        "Contact", "contact", "Contrast", "Contra", "Vortrag", "Ertrag", "Verdrag",
        "Overeenkomstig",
    ])
    func aWordOfItsOwnNamesNoKind(_ word: String) {
        #expect(DocumentKind(word: word) == nil)
    }

    // MARK: - The language of a folder's names

    @Test func aWordOfTwoLanguagesSaysNothingAboutTheLanguage() {
        #expect(DocumentKind.language(ofNames: ["2026 Acme - Contract.pdf"]) == nil)
    }

    @Test func theOtherKindWordsBesideItGiveTheLanguage() {
        let names = ["2026 Acme - Contract.pdf", "2026 Acme - Factuur.pdf"]
        #expect(DocumentKind.language(ofNames: names) == "nl")
    }

    @Test func aContractsWordOfOneLanguageGivesIt() {
        #expect(DocumentKind.language(ofNames: ["2026 Acme - Vertrag.pdf"]) == "de")
        #expect(DocumentKind.language(ofNames: ["2026 Acme - Overeenkomst.pdf"]) == "nl")
    }
}
