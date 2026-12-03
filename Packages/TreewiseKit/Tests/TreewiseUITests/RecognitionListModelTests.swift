import Foundation
import Testing
import TreewiseCore
import TreewiseModuleInterface
import TreewiseUI

/// The Recognition list's editor and its line in Settings › Names (ADR 0159).
@MainActor
@Suite struct RecognitionListModelTests {
    private let settings = BrowserSettings(store: MemorySettingsStore())

    private func model(preferred: [String] = ["nl-NL"]) -> RecognitionListModel {
        RecognitionListModel(
            settings: settings,
            builtIn: [
                "nl": Self.words("Factuurnummer"), "en": Self.words("Invoice number"),
                "de": Self.words("Rechnungsnummer"),
            ], preferredLanguages: { preferred })
    }

    private static func words(_ label: String) -> RecognitionList {
        var list = RecognitionList()
        list.add(label, to: .number)
        return list
    }

    @Test func addsAWordToTheSectionShownAndKeepsIt() {
        let model = model()
        model.selected = .field(.number)
        model.add("Fact.nr.")
        #expect(model.words == ["Fact.nr."])
        #expect(settings.recognition.words(for: .number) == ["Fact.nr."])
        #expect(model.count(of: .field(.number)) == 1)
        #expect(model.count(of: .field(.subject)) == 0)
    }

    /// Treewise's own words per language, only the Mac's and English (ADR 0162).
    @Test func showsTheBuiltInWordsPerLanguageOfTheMacAndEnglish() {
        let model = model()
        model.selected = .field(.number)
        #expect(model.languages == ["nl", "en"])
        #expect(model.builtInWords(in: "nl") == ["Factuurnummer"])
        #expect(model.builtInWords(in: "en") == ["Invoice number"])
        model.selected = .kind(.quote)
        #expect(model.builtInWords(in: "nl").contains("Offerte"))
        #expect(!model.builtInWords(in: "nl").contains("Quote"))
    }

    @Test func namesEachLanguageInItself() {
        #expect(RecognitionListModel.ownName(of: "nl") == "Nederlands")
        #expect(RecognitionListModel.ownName(of: "en") == "English")
        #expect(RecognitionListModel.ownName(of: "de") == "Deutsch")
    }

    @Test func turnsALanguageOffAndKeepsIt() {
        let model = model()
        model.setLanguage("en", on: false)
        #expect(!model.isOn("en"))
        #expect(model.readLanguages == ["nl"])
        #expect(settings.recognition.turnedOffLanguages == ["en"])
    }

    @Test func keepsOneLanguageOn() {
        let model = model()
        model.setLanguage("en", on: false)
        #expect(!model.canTurnOff("nl"))
        model.setLanguage("nl", on: false)
        #expect(model.isOn("nl"))
    }

    @Test func saysWhyALanguageIsThere() {
        let model = model()
        #expect(model.isTheMacs("nl"))
        #expect(!model.isTheMacs("en"))
    }

    @Test func removesAWord() {
        let model = model()
        model.selected = .kind(.invoice)
        model.add("Kassabon")
        model.remove("Kassabon")
        #expect(settings.recognition.isEmpty)
    }

    @Test func findsSenderNamesByEitherForm() {
        let model = model()
        model.addSender(inDocument: "Acme Kabeltechniek B.V.", inNames: "Acme")
        model.addSender(inDocument: "Groot Glas", inNames: "Glas")
        #expect(model.senders(matching: "kabel").map(\.inNames) == ["Acme"])
        #expect(model.senders(matching: "glas").map(\.inNames) == ["Glas"])
        #expect(model.senders(matching: " ").count == 2)
        #expect(model.count(of: .senders) == 2)
    }

    @Test func importsWhatTheListLacks() throws {
        let model = model()
        model.selected = .field(.number)
        model.add("Ref")
        var other = RecognitionList()
        other.add("ref", to: .number)
        other.add("Omschrijving", to: .subject)
        other.addSender(inDocument: "Acme B.V.", inNames: "Acme")
        let added = try model.importList(JSONEncoder().encode(other))
        #expect(added == 2)
        #expect(settings.recognition.words(for: .number) == ["Ref"])
        #expect(settings.recognition.words(for: .subject) == ["Omschrijving"])
    }

    @Test func exportsWhatItImportsBack() throws {
        let model = model()
        model.selected = .field(.date)
        model.add("Opgemaakt op")
        let file = try model.exported()
        let fresh = RecognitionListModel(
            settings: BrowserSettings(store: MemorySettingsStore()), builtIn: [:])
        #expect(try fresh.importList(file) == 1)
    }

    @Test func refusesAFileThatIsNoList() {
        #expect(throws: (any Error).self) { try model().importList(Data("[1]".utf8)) }
    }

    // MARK: - The line in Settings › Names

    private static let reader = AddOnDescription(
        id: "reader", contentTypes: ["public.item"], neededContent: [.text], fields: [],
        defaultTemplate: "{text}", name: "Reader")
    private static let namesOnly = AddOnDescription(
        id: "names", contentTypes: ["public.item"], neededContent: [], fields: [],
        defaultTemplate: "{text}", isFree: true, name: "Names")

    @Test func showsTheLineWhileAnAddOnThatReadsContentsIsOn() {
        let line = RecognitionLine.state(
            on: [Self.reader], off: [], list: RecognitionList())
        #expect(line == .shown(summary: RecognitionLine.summary(of: RecognitionList())))
    }

    @Test func greysTheLineWhileItIsOffAndTheUserHasWords() {
        var list = RecognitionList()
        list.add("Ref", to: .number)
        let line = RecognitionLine.state(on: [Self.namesOnly], off: [Self.reader], list: list)
        #expect(line == .off(summary: RecognitionLine.summary(of: list), addOn: "Reader"))
    }

    @Test func hidesTheLineWithoutWordsOrAnAddOnThatReadsContents() {
        #expect(
            RecognitionLine.state(on: [Self.namesOnly], off: [Self.reader], list: RecognitionList())
                == .hidden)
        var list = RecognitionList()
        list.add("Ref", to: .number)
        #expect(RecognitionLine.state(on: [Self.namesOnly], off: [], list: list) == .hidden)
    }
}
