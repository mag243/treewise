import Observation
import TreewiseCore

/// Treewise as the Mac's file viewer in Finder's place (ADR 0177): the switch in Settings,
/// what happens at launch when the Mac's setting names another app or none, and where a
/// folder from outside opens. Kept for this Mac alone, as the Mac's setting is.
@MainActor
@Observable
public final class FileViewerModel {
    /// What the check at launch leaves for the app to do.
    public enum AtLaunch: Equatable, Sendable {
        /// Nothing to show.
        case nothing
        /// Ask whether to turn it on again; `other` is the app the setting names.
        case ask(other: String?)
        /// Writing the setting again failed; the switch is off.
        case failed
    }

    private enum Key {
        static let isOn = "showsFilesInsteadOfFinder"
        static let turnsOnAgainUnasked = "turnsFileViewerOnAgainUnasked"
        static let outsideOpensIn = "outsideOpensIn"
    }

    @ObservationIgnored private let store: any SettingsStoring
    @ObservationIgnored private let setting: any FileViewerSetting
    private let own: String

    /// Whether the user chose Treewise as the file viewer.
    public private(set) var isOn: Bool {
        didSet { store.setSetting(String(isOn), for: Key.isOn) }
    }

    /// Whether a setting that is gone is written again at launch without asking.
    public var turnsOnAgainUnasked: Bool {
        didSet { store.setSetting(String(turnsOnAgainUnasked), for: Key.turnsOnAgainUnasked) }
    }

    /// Where a folder or file another app asks Treewise to show opens.
    public var outsideOpensIn: OutsidePlacement {
        didSet { store.setSetting(outsideOpensIn.rawValue, for: Key.outsideOpensIn) }
    }

    /// - Parameters:
    ///   - store: where the user's choices are kept.
    ///   - setting: the Mac's setting, or a stand-in for it.
    ///   - own: Treewise's bundle identifier.
    public init(store: any SettingsStoring, setting: any FileViewerSetting, own: String) {
        self.store = store
        self.setting = setting
        self.own = own
        isOn = store.setting(Key.isOn) == "true"
        turnsOnAgainUnasked = store.setting(Key.turnsOnAgainUnasked) == "true"
        outsideOpensIn =
            store.setting(Key.outsideOpensIn).flatMap(OutsidePlacement.init(rawValue:)) ?? .newTab
    }

    /// Names Treewise in the Mac's setting; false, and off, when that cannot be written.
    @discardableResult
    public func turnOn() -> Bool {
        isOn = setting.name(own)
        return isOn
    }

    /// Removes the Mac's setting when it names Treewise; another app's is left as it is.
    public func turnOff() {
        isOn = false
        if setting.named == own { _ = setting.name(nil) }
    }

    /// Looks at the Mac's setting at launch and does what needs no answer: a setting that
    /// names Treewise counts as chosen, and one that is gone is written again when the user
    /// chose that.
    public func checkAtLaunch() -> AtLaunch {
        let check = FileViewerCheck.atLaunch(
            wanted: isOn, named: setting.named, own: own, restoresUnasked: turnsOnAgainUnasked)
        switch check {
        case .nothing: return .nothing
        case .adopt:
            isOn = true
            return .nothing
        case .writeAgain: return turnOn() ? .nothing : .failed
        case .ask(let other): return .ask(other: other)
        }
    }

    /// Takes the answer to the question at launch: turns it on again, and from now on
    /// unasked when `unaskedFromNowOn`, or turns the switch off. False when turning on
    /// failed.
    @discardableResult
    public func answer(turnOnAgain: Bool, unaskedFromNowOn: Bool) -> Bool {
        guard turnOnAgain else {
            isOn = false
            return true
        }
        if unaskedFromNowOn { turnsOnAgainUnasked = true }
        return turnOn()
    }
}
