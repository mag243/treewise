import Foundation
import Testing
import TreewiseCore

/// The languages documents are read in (ADR 0162): those Treewise knows among the Mac's,
/// and English, each on until the user turns it off.
@Suite struct DocumentLanguagesTests {
    private static let known = ["nl", "en", "de"]

    @Test func showsTheMacsLanguagesItKnowsAndEnglish() {
        #expect(
            DocumentLanguages.shown(known: Self.known, preferred: ["nl-NL"]) == ["nl", "en"])
    }

    @Test func followsTheMacsOrder() {
        #expect(
            DocumentLanguages.shown(known: Self.known, preferred: ["de-DE", "nl-NL"])
                == ["de", "nl", "en"])
    }

    @Test func showsEnglishOnceWhereTheMacHasIt() {
        #expect(
            DocumentLanguages.shown(known: Self.known, preferred: ["en-GB", "nl-NL"])
                == ["en", "nl"])
    }

    @Test func showsNoLanguageItDoesNotKnow() {
        #expect(
            DocumentLanguages.shown(known: Self.known, preferred: ["es-ES", "nl-NL"])
                == ["nl", "en"])
    }

    @Test func showsNoLanguageTheMacDoesNotHave() {
        #expect(!DocumentLanguages.shown(known: Self.known, preferred: ["nl"]).contains("de"))
    }

    @Test func showsNoEnglishWhereItHasNoEnglishWords() {
        #expect(DocumentLanguages.shown(known: ["nl"], preferred: ["nl-NL"]) == ["nl"])
    }

    @Test func readsEachShownLanguageUntilTurnedOff() {
        #expect(
            DocumentLanguages.inUse(known: Self.known, preferred: ["nl-NL"], turnedOff: ["en"])
                == ["nl"])
    }

    @Test func aLanguageTurnedOffThatTheMacLacksChangesNothing() {
        #expect(
            DocumentLanguages.inUse(known: Self.known, preferred: ["nl-NL"], turnedOff: ["de"])
                == ["nl", "en"])
    }

    @Test func oneStaysOn() {
        #expect(
            DocumentLanguages.inUse(
                known: Self.known, preferred: ["nl-NL"], turnedOff: ["nl", "en"]) == ["nl"])
    }

    @Test func aListKeepsTheLanguagesTurnedOff() throws {
        var list = RecognitionList()
        list.setLanguage("en", on: false)
        #expect(list.turnedOffLanguages == ["en"])
        list.setLanguage("en", on: true)
        #expect(list.turnedOffLanguages.isEmpty)
    }

    @Test func aListReadsAndWritesTheLanguagesTurnedOff() throws {
        var list = RecognitionList()
        list.setLanguage("de", on: false)
        let data = try JSONEncoder().encode(list)
        #expect(
            try JSONDecoder().decode(RecognitionList.self, from: data).turnedOffLanguages == ["de"])
    }
}
