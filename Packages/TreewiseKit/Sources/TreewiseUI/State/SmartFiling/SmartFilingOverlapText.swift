import Foundation
import TreewiseCore

/// The words for a folder inside or above one Treewise learns from.
public enum SmartFilingOverlapText {
    /// Why a folder inside one learned from is refused.
    public static func message(_ overlap: SmartFilingOverlap) -> String {
        guard case .inside(let outer) = overlap else { return "" }
        return String(
            localized: "Treewise already learns from it, through “\(name(outer.path))”.",
            bundle: .module)
    }

    /// Whether `folder` is to replace those inside it learned from.
    public static func question(_ overlap: SmartFilingOverlap, folder: FileItem.ID) -> String {
        guard case .above(let inner) = overlap else { return "" }
        let outer = name(folder.rawValue)
        guard inner.count == 1, let only = inner.first else {
            return String(
                localized:
                    "“\(outer)” holds \(inner.count) folders Treewise learns from. Replace them with “\(outer)”?",
                bundle: .module)
        }
        return String(
            localized:
                "“\(outer)” holds “\(name(only.path))”, which Treewise learns from. Replace it with “\(outer)”?",
            bundle: .module)
    }

    private static func name(_ path: String) -> String {
        ProposedName.shownName(fromDisk: (path as NSString).lastPathComponent)
    }
}
