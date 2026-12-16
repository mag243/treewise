import Testing
import TreewiseCore
import TreewiseUI

/// Treewise as the Mac's file viewer: the switch and what happens at launch (ADR 0177).
@MainActor
@Suite struct FileViewerModelTests {
    private static let own = "me.example.treewise"
    private static let other = "com.example.other"

    /// A Mac whose setting names `named`, where the user chose `wanted`.
    private struct Mac {
        let store = MemorySettingsStore()
        let setting: StandInFileViewerSetting
        let model: FileViewerModel

        @MainActor
        init(named: String? = nil, wanted: Bool = false, unasked: Bool = false) {
            setting = StandInFileViewerSetting(store: store)
            if wanted { _ = FileViewerModel(store: store, setting: setting, own: own).turnOn() }
            _ = setting.name(named)
            model = FileViewerModel(store: store, setting: setting, own: own)
            model.turnsOnAgainUnasked = unasked
        }
    }

    @Test func turningOnNamesTreewise() {
        let mac = Mac()
        #expect(mac.model.turnOn())
        #expect(mac.setting.named == Self.own)
        #expect(mac.model.isOn)
    }

    @Test func turningOffRemovesTheSetting() {
        let mac = Mac(named: Self.own, wanted: true)
        mac.model.turnOff()
        #expect(mac.setting.named == nil)
        #expect(!mac.model.isOn)
    }

    @Test func turningOffLeavesAnotherAppsSetting() {
        let mac = Mac(named: Self.other, wanted: true)
        mac.model.turnOff()
        #expect(mac.setting.named == Self.other)
        #expect(!mac.model.isOn)
    }

    @Test func staysOffWhenTheSettingCannotBeWritten() {
        let mac = Mac()
        mac.setting.refusesWrites = true
        #expect(!mac.model.turnOn())
        #expect(!mac.model.isOn)
    }

    @Test func asksAtLaunchWhenTheSettingIsGone() {
        let mac = Mac(named: nil, wanted: true)
        #expect(mac.model.checkAtLaunch() == .ask(other: nil))
        #expect(mac.setting.named == nil, "nothing is written before the answer")
        #expect(mac.model.isOn, "the choice stands until the answer")
    }

    @Test func asksAtLaunchNamingAnotherApp() {
        let mac = Mac(named: Self.other, wanted: true, unasked: true)
        #expect(mac.model.checkAtLaunch() == .ask(other: Self.other))
    }

    @Test func writesAgainUnaskedAtLaunch() {
        let mac = Mac(named: nil, wanted: true, unasked: true)
        #expect(mac.model.checkAtLaunch() == .nothing)
        #expect(mac.setting.named == Self.own)
    }

    @Test func turnsOffWhenWritingAgainFails() {
        let mac = Mac(named: nil, wanted: true, unasked: true)
        mac.setting.refusesWrites = true
        #expect(mac.model.checkAtLaunch() == .failed)
        #expect(!mac.model.isOn)
    }

    @Test func takesOverASettingThatNamesTreewise() {
        let mac = Mac(named: Self.own, wanted: false)
        #expect(mac.model.checkAtLaunch() == .nothing)
        #expect(mac.model.isOn)
    }

    @Test func answeringTurnOnAgainWritesAndKeepsTheChoiceToDoSoUnasked() {
        let mac = Mac(named: Self.other, wanted: true)
        #expect(mac.model.answer(turnOnAgain: true, unaskedFromNowOn: true))
        #expect(mac.setting.named == Self.own)
        #expect(mac.model.turnsOnAgainUnasked)
    }

    @Test func answeringLeaveOffTurnsTheSwitchOff() {
        let mac = Mac(named: Self.other, wanted: true)
        #expect(mac.model.answer(turnOnAgain: false, unaskedFromNowOn: false))
        #expect(mac.setting.named == Self.other)
        #expect(!mac.model.isOn)
        #expect(mac.model.checkAtLaunch() == .nothing, "nothing is asked again")
    }

    @Test func theChoicesAreKeptForTheNextLaunch() {
        let mac = Mac(named: Self.own, wanted: true, unasked: true)
        mac.model.outsideOpensIn = .newWindow

        let again = FileViewerModel(store: mac.store, setting: mac.setting, own: Self.own)
        #expect(again.isOn)
        #expect(again.turnsOnAgainUnasked)
        #expect(again.outsideOpensIn == .newWindow)
    }

    @Test func aFolderFromOutsideOpensInANewTabUnlessChosenOtherwise() {
        #expect(Mac().model.outsideOpensIn == .newTab)
    }
}
