import Foundation
import TreewiseCore
import TreewiseFileSystem

/// The words for a folder inside or above one Treewise learns from.
public enum SmartFilingOverlapText {
    /// What a question says: the question itself and what it is about. A folder is named once.
    public struct Words: Equatable, Sendable {
        /// The question, or what is refused.
        public let title: String
        /// Why it is asked.
        public let detail: String
    }

    /// Why a folder inside one learned from is refused.
    public static func message(_ outer: SmartFilingFolder) -> Words {
        Words(
            title: String(localized: "Treewise already learns from this folder", bundle: .module),
            detail: String(localized: "It is part of “\(name(outer.path))”.", bundle: .module))
    }

    /// Whether `folder` is to replace those inside it learned from.
    public static func question(_ inner: [SmartFilingFolder], folder: FileItem.ID) -> Words {
        let title = String(
            localized: "Learn from “\(name(folder.rawValue))” instead?", bundle: .module)
        guard inner.count == 1, let only = inner.first else {
            return Words(
                title: title,
                detail: String(
                    localized:
                        "It contains \(inner.count) folders Treewise already learns from.",
                    bundle: .module))
        }
        return Words(
            title: title,
            detail: String(
                localized: "It contains “\(name(only.path))”, which Treewise already learns from.",
                bundle: .module))
    }

    private static func name(_ path: String) -> String {
        ShortName.text(
            ProposedName.shownName(fromDisk: (path as NSString).lastPathComponent))
    }
}
