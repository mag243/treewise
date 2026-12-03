import TreewiseCore
import TreewiseModuleInterface

/// The Recognition list's one line in Settings › Names (ADR 0159): shown while an add-on
/// that reads contents is on; greyed, with that add-on's name, while it is off and the user
/// has words of their own; hidden otherwise, as in the free app.
public enum RecognitionLine: Equatable, Sendable {
    case hidden
    /// Shown, with what the user added.
    case shown(summary: String)
    /// Greyed: the add-on that reads contents is off.
    case off(summary: String, addOn: String)

    /// The line for these add-ons, split as `AddOnsInUse` does, and the user's list.
    @MainActor
    public static func state(
        on: [AddOnDescription], off: [AddOnDescription], list: RecognitionList
    ) -> RecognitionLine {
        let readsContents = { (addOn: AddOnDescription) in !addOn.names.neededContent.isEmpty }
        if on.contains(where: readsContents) { return .shown(summary: summary(of: list)) }
        guard let reader = off.first(where: readsContents), !list.isEmpty else { return .hidden }
        return .off(summary: summary(of: list), addOn: NameReviewText.name(of: reader))
    }

    /// The words and sender names the user added to the add-on's own (ADR 0159).
    public static func summary(of list: RecognitionList) -> String {
        guard !list.isEmpty else {
            return String(localized: "Only Treewise’s own words", bundle: .module)
        }
        return String(
            localized: "Your words: \(list.wordCount) · Sender names: \(list.senderCount)",
            bundle: .module)
    }
}
