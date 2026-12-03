import Testing
import TreewiseCore
import TreewiseUI

/// The user's Recognition list in the settings (ADR 0159): kept, empty at first, and its
/// changes told to the sync, but not those it brings (ADR 0144).
@MainActor
@Suite struct BrowserSettingsRecognitionTests {
    @Test func startsEmpty() {
        #expect(BrowserSettings(store: MemorySettingsStore()).recognition.isEmpty)
    }

    @Test func keepsTheList() {
        let store = MemorySettingsStore()
        let settings = BrowserSettings(store: store)
        settings.recognition.add("Fact.nr.", to: .number)
        settings.recognition.addSender(inDocument: "Acme B.V.", inNames: "Acme")
        #expect(BrowserSettings(store: store).recognition == settings.recognition)
    }

    @Test func aChangeIsToldWithWhatItWas() {
        let settings = BrowserSettings(store: MemorySettingsStore())
        var told: [(RecognitionList, RecognitionList)] = []
        settings.recognitionChanged = { told.append(($0, $1)) }
        settings.recognition.add("Ref", to: .number)
        #expect(told.count == 1)
        #expect(told.first?.0 == RecognitionList())
        #expect(told.first?.1 == settings.recognition)
    }

    @Test func aListTakenOverFromAnotherDeviceIsNotToldButKept() {
        let store = MemorySettingsStore()
        let settings = BrowserSettings(store: store)
        var told = 0
        settings.recognitionChanged = { _, _ in told += 1 }
        var list = RecognitionList()
        list.add("Ref", to: .number)
        settings.takeOver(list)
        #expect(told == 0)
        #expect(BrowserSettings(store: store).recognition == list)
    }
}
