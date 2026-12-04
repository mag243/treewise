import Foundation
import TreewiseCore

extension NameReviewText {
    /// Why a name leaves fields open, as the panel beside the list says it (ADR 0159).
    public static func text(for reason: GapReason) -> String {
        switch reason {
        case .filledByAddOnThatIsOff(let keys, let addOn):
            let fields = list(keys)
            switch (keys.count == 1, addOn) {
            case (true, let addOn?):
                return String(
                    localized: "\(fields) is filled in by \(addOn), which is off.", bundle: .module)
            case (false, let addOn?):
                return String(
                    localized: "\(fields) are filled in by \(addOn), which is off.", bundle: .module
                )
            case (true, nil):
                return String(
                    localized: "\(fields) is filled in by an add-on that reads contents.",
                    bundle: .module)
            case (false, nil):
                return String(
                    localized: "\(fields) are filled in by an add-on that reads contents.",
                    bundle: .module)
            }
        case .notFound(let keys):
            return String(localized: "No \(list(keys)) found in the document.", bundle: .module)
        case .noValue(let keys):
            return String(
                localized: "Nothing fills in \(list(keys)) for this file; type it in the name.",
                bundle: .module)
        }
    }

    /// What the folder leaves out of a name, while it leaves out such fields.
    public static func leftOut(_ keys: [String]) -> String {
        String(
            localized: "Leaving out \(list(keys)), which no add-on that is on fills in.",
            bundle: .module)
    }

    /// The panel's button that leaves such fields out in this folder.
    public static var leaveThemOut: String {
        String(localized: "Leave Them Out in This Folder", bundle: .module)
    }

    /// The panel's button that shows them as gaps again.
    public static var showThemAsGaps: String {
        String(localized: "Show Them as Gaps", bundle: .module)
    }

    /// The folder's checkbox among its add-on choices.
    public static var leaveOutUnfilledFields: String {
        String(localized: "Leave out what no add-on fills in", bundle: .module)
    }

    /// Fields as the pattern writes them, `{sender}`, joined as the app's language joins a
    /// list.
    static func list(_ keys: [String]) -> String {
        ListFormatter.localizedString(byJoining: keys.map { "{\($0)}" })
    }
}
