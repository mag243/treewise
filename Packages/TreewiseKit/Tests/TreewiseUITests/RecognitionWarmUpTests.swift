import Synchronization
import Testing
import TreewiseCore
import TreewiseModuleInterface
import TreewiseTestSupport
import TreewiseUI

/// Loading the model that reads a logo's text before a logo needs it (ADR 0163).
@MainActor
@Suite struct RecognitionWarmUpTests {
    private static let logoReader = AddOnDescription(
        id: "contents", contentTypes: ["public.item"], neededContent: [.text, .pictureText],
        fields: [.init(name: "sender", kind: .text)], defaultTemplate: "Co {sender}",
        isFree: false, name: "Contents", contentReadTypes: ["com.adobe.pdf"])
    private static let free = AddOnDescription(
        id: AddOnDescription.defaultModuleID, contentTypes: ["public.item"], neededContent: [],
        fields: [], defaultTemplate: "{text}", isFree: true)
    /// The add-ons for names, which one turned off is weighed against.
    private static let catalog = [free.id, logoReader.id]
    private static let textReader = AddOnDescription(
        id: "text", contentTypes: ["public.item"], neededContent: [.text],
        fields: [.init(name: "sender", kind: .text)], defaultTemplate: "Co {sender}",
        isFree: false, name: "Text", contentReadTypes: ["com.adobe.pdf"])

    /// How often the model was warmed.
    private final class Warmings: Sendable {
        let count = Mutex(0)
        func warm() { count.withLock { $0 += 1 } }
        var total: Int { count.withLock { $0 } }
    }

    private let warmings = Warmings()

    private func warmUp() -> RecognitionWarmUp {
        let warmings = warmings
        return RecognitionWarmUp { warmings.warm() }
    }

    private static func host(_ modules: [AddOnDescription]) -> ScriptedModuleHost {
        ScriptedModuleHost(modules: [free] + modules, answers: [:])
    }

    @Test func warmsWhenAnAddOnThatReadsLogosIsOn() async {
        await warmUp().warmIfDue(
            host: Self.host([Self.logoReader]), licence: .none, preferences: AddOnPreferences())
        #expect(warmings.total == 1)
    }

    @Test func warmsOnceHoweverOftenAsked() async {
        let warmUp = warmUp()
        let host = Self.host([Self.logoReader])
        await warmUp.warmIfDue(host: host, licence: .none, preferences: AddOnPreferences())
        await warmUp.warmIfDue(host: host, licence: .none, preferences: AddOnPreferences())
        #expect(warmings.total == 1)
    }

    /// Smart Filing reads a sender's logo too, while it learns (ADR 0189).
    @Test func warmsWhenAnAddOnForFilingThatReadsLogosIsOn() async {
        let smartFiling = AddOnDescription(
            id: "filing",
            kind: .smartFiling(
                SmartFilingCapabilities(
                    contentTypes: ["com.adobe.pdf"], neededContent: [.text, .pictureText],
                    contentPages: 3, version: 1)))
        await warmUp().warmIfDue(
            host: Self.host([smartFiling]), licence: .none, preferences: AddOnPreferences())
        #expect(warmings.total == 1)
    }

    @Test func warmsNothingForAnAddOnThatReadsNoLogos() async {
        await warmUp().warmIfDue(
            host: Self.host([Self.textReader]), licence: .none, preferences: AddOnPreferences())
        #expect(warmings.total == 0)
    }

    @Test func warmsNothingWhileTheAddOnIsOff() async {
        var preferences = AddOnPreferences()
        preferences.setOn(Self.logoReader.id, on: false, catalog: Self.catalog)
        await warmUp().warmIfDue(
            host: Self.host([Self.logoReader]), licence: .none, preferences: preferences)
        #expect(warmings.total == 0)
    }

    /// Turned on later, as in Settings, it warms then.
    @Test func warmsWhenTheAddOnIsTurnedOn() async {
        let warmUp = warmUp()
        let host = Self.host([Self.logoReader])
        var preferences = AddOnPreferences()
        preferences.setOn(Self.logoReader.id, on: false, catalog: Self.catalog)
        await warmUp.warmIfDue(host: host, licence: .none, preferences: preferences)
        preferences.setOn(Self.logoReader.id, on: true, catalog: Self.catalog)
        await warmUp.warmIfDue(host: host, licence: .none, preferences: preferences)
        #expect(warmings.total == 1)
    }
}
