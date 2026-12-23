import TreewiseModuleInterface

/// How an add-on's card in Settings' Add-ons tab shows (ADR 0092): whether it is on and
/// can be switched, and the tone of its badge. Whether it is open is the tab's selection.
public struct AddOnCard: Equatable, Sendable {
    /// The tone of the badge, by the add-on's licence.
    public enum Tone: Equatable, Sendable {
        case free, licensed, trial, notTried, needsLicence, beta
    }

    /// Whether the add-on is on: chosen on, and allowed to work.
    public let isOn: Bool
    /// Whether its switch can be used: not while it may not work, nor while it is the last
    /// add-on on that may work (ADR 0070).
    public let canSwitch: Bool
    public let tone: Tone

    /// Whether On in new folders can be changed: while the add-on is on, and not when it is
    /// the last add-on on in new folders, which stays on there (ADR 0070).
    public let newFoldersCanSwitch: Bool
    /// Whether the card offers its on/off and On in new folders: not for the only add-on
    /// that may work, which stays on everywhere, so there is nothing to choose (ADR 0092).
    public let hasChoices: Bool
    /// Whether the card shows its on/off switch: where it has choices and the add-on may
    /// work. One not tried, or without its licence, shows how to try or buy it instead of a
    /// switch that cannot move.
    public let showsSwitch: Bool

    /// Whether the card offers On in new folders: for an add-on for names, where there is
    /// something to choose and the add-on may work.
    public let offersNewFolders: Bool

    /// The card of an add-on chosen on or off (`isOnSetting`), with its licence when it is
    /// paid, `isLastWorking` when it is the last add-on on that may work, and
    /// `isLastInNewFolders` when it is the last add-on on in new folders, and
    /// `isOnlyWorking` when no other add-on may work. One that does not propose names is
    /// neither on nor off in a new folder (ADR 0188). One in beta says so while it may not
    /// work, as no one can get a licence for it by themselves (ADR 0197).
    public init(
        isOnSetting: Bool, licence: ModuleLicenceState?, isLastWorking: Bool,
        isLastInNewFolders: Bool = false, isOnlyWorking: Bool = false,
        proposesNames: Bool = true, isBeta: Bool = false
    ) {
        let isLocked = licence.map { !$0.mayWork } ?? false
        isOn = isOnSetting && !isLocked
        canSwitch = !isLocked && !(isOn && isLastWorking)
        newFoldersCanSwitch = isOn && !isLastInNewFolders
        hasChoices = !isOnlyWorking
        showsSwitch = hasChoices && !isLocked
        offersNewFolders = proposesNames && hasChoices && (canSwitch || isOn)
        tone =
            switch licence {
            case .notTried where isBeta, .unlicensed where isBeta: .beta
            case nil: .free
            case .licensed: .licensed
            case .trial: .trial
            case .notTried: .notTried
            case .unlicensed: .needsLicence
            }
    }
}
