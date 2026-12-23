import Testing
import TreewiseModuleInterface
import TreewiseUI

/// An add-on's card in Settings' Add-ons tab (ADR 0092): on, switchable, and the tone of
/// its badge.
@Suite struct AddOnCardTests {
    struct Case: Sendable, CustomTestStringConvertible {
        let chosenOn: Bool
        let licence: ModuleLicenceState?
        let isLastWorking: Bool
        let isOn: Bool
        let canSwitch: Bool

        var testDescription: String {
            "chosen \(chosenOn ? "on" : "off"), \(licence.map { "\($0)" } ?? "free")"
                + (isLastWorking ? ", last working" : "")
        }
    }

    private static let licensed = ModuleLicenceState.licensed(licensee: "Test")

    private static let cases: [Case] = [
        Case(
            chosenOn: true, licence: nil, isLastWorking: false,
            isOn: true, canSwitch: true),
        Case(
            chosenOn: false, licence: nil, isLastWorking: false,
            isOn: false, canSwitch: true),
        Case(
            chosenOn: true, licence: nil, isLastWorking: true,
            isOn: true, canSwitch: false),
        Case(
            chosenOn: true, licence: licensed, isLastWorking: false,
            isOn: true, canSwitch: true),
        Case(
            chosenOn: false, licence: licensed, isLastWorking: false,
            isOn: false, canSwitch: true),
        Case(
            chosenOn: false, licence: .trial(daysLeft: 3), isLastWorking: false,
            isOn: false, canSwitch: true),
        Case(
            chosenOn: true, licence: .notTried, isLastWorking: false,
            isOn: false, canSwitch: false),
        Case(
            chosenOn: false, licence: .notTried, isLastWorking: false,
            isOn: false, canSwitch: false),
        Case(
            chosenOn: true, licence: .unlicensed, isLastWorking: false,
            isOn: false, canSwitch: false),
        Case(
            chosenOn: false, licence: .unlicensed, isLastWorking: true,
            isOn: false, canSwitch: false),
    ]

    @Test(arguments: [
        (ModuleLicenceState.notTried, false), (.unlicensed, false), (.trial(daysLeft: 3), true),
        (licensed, true),
    ])
    func showsASwitchOnlyWhileTheAddOnMayWork(licence: ModuleLicenceState, shows: Bool) {
        let card = AddOnCard(isOnSetting: false, licence: licence, isLastWorking: false)
        #expect(card.showsSwitch == shows)
    }

    @Test func showsTheSwitchOfAFreeAddOnBesideAnother() {
        #expect(AddOnCard(isOnSetting: true, licence: nil, isLastWorking: false).showsSwitch)
        #expect(
            !AddOnCard(isOnSetting: true, licence: nil, isLastWorking: true, isOnlyWorking: true)
                .showsSwitch, "the only add-on that may work has no choices")
    }

    @Test(arguments: cases)
    func switchesOnlyAnAddOnThatMayWork(_ expected: Case) {
        let card = AddOnCard(
            isOnSetting: expected.chosenOn, licence: expected.licence,
            isLastWorking: expected.isLastWorking)
        #expect(card.isOn == expected.isOn)
        #expect(card.canSwitch == expected.canSwitch)
        #expect(card.newFoldersCanSwitch == expected.isOn)
    }

    @Test func offersNoChoicesForTheOnlyAddOnThatMayWork() {
        let only = AddOnCard(
            isOnSetting: true, licence: nil, isLastWorking: true, isOnlyWorking: true)
        #expect(!only.hasChoices)
        let oneOfTwo = AddOnCard(
            isOnSetting: true, licence: nil, isLastWorking: true, isOnlyWorking: false)
        #expect(oneOfTwo.hasChoices)
    }

    @Test func onInNewFoldersCannotBeTurnedOffForTheLastAddOnOnThere() {
        let last = AddOnCard(
            isOnSetting: true, licence: nil, isLastWorking: false, isLastInNewFolders: true)
        #expect(!last.newFoldersCanSwitch)
        let other = AddOnCard(
            isOnSetting: true, licence: nil, isLastWorking: false, isLastInNewFolders: false)
        #expect(other.newFoldersCanSwitch)
        let off = AddOnCard(
            isOnSetting: false, licence: nil, isLastWorking: false, isLastInNewFolders: false)
        #expect(!off.newFoldersCanSwitch)
    }

    @Test(
        arguments: [
            (nil, AddOnCard.Tone.free),
            (licensed, .licensed),
            (.trial(daysLeft: 3), .trial),
            (.notTried, .notTried),
            (.unlicensed, .needsLicence),
        ] as [(ModuleLicenceState?, AddOnCard.Tone)])
    func tonesTheBadgeByTheLicence(licence: ModuleLicenceState?, tone: AddOnCard.Tone) {
        #expect(AddOnCard(isOnSetting: true, licence: licence, isLastWorking: false).tone == tone)
    }

    /// One in beta that may not work says so in place of needing a licence, which nobody can
    /// get; with a licence it is as any other (ADR 0197).
    @Test(
        arguments: [
            (.unlicensed, .beta), (.notTried, .beta), (licensed, .licensed),
            (.trial(daysLeft: 3), .trial),
        ] as [(ModuleLicenceState, AddOnCard.Tone)])
    func tonesAnAddOnInBetaAsBetaUntilItMayWork(
        licence: ModuleLicenceState, tone: AddOnCard.Tone
    ) {
        let card = AddOnCard(
            isOnSetting: true, licence: licence, isLastWorking: false, isBeta: true)
        #expect(card.tone == tone)
    }

    /// Only add-ons for names are on or off in a new folder (ADR 0188).
    @Test func anAddOnForSmartFilingHasASwitchAndNothingForNewFolders() {
        let card = AddOnCard(
            isOnSetting: true, licence: Self.licensed, isLastWorking: false, proposesNames: false)
        #expect(card.showsSwitch)
        #expect(card.canSwitch)
        #expect(!card.offersNewFolders)
    }

    @Test func anAddOnForNamesOffersNewFoldersWhileThereIsAChoice() {
        let one = AddOnCard(isOnSetting: true, licence: nil, isLastWorking: false)
        #expect(one.offersNewFolders)
        let only = AddOnCard(
            isOnSetting: true, licence: nil, isLastWorking: true, isOnlyWorking: true)
        #expect(!only.offersNewFolders)
    }
}
