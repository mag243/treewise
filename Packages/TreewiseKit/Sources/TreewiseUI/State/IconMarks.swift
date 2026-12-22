import Foundation
import TreewiseCore

/// The marks on an item's icon and what they mean, for its tooltip and VoiceOver (ADR 0195).
public struct IconMarks: Hashable, Sendable {
    /// The item's git state; an ignored item's icon is dimmed (ADR 0149).
    public let git: GitItemState?
    /// The pattern kept for the folder.
    public let pattern: String?

    /// Creates the marks of an item.
    public init(git: GitItemState? = nil, pattern: String? = nil) {
        self.git = git
        self.pattern = pattern
    }

    /// A line for each mark, git's first; nil without marks.
    public func text(locale: Locale) -> String? {
        let lines = [gitText(locale: locale), patternText(locale: locale)].compactMap(\.self)
        return lines.isEmpty ? nil : lines.joined(separator: "\n")
    }

    /// What git's mark, or the dimmed icon, means.
    public func gitText(locale: Locale) -> String? {
        let bundle = Bundle.module.localizationBundle(for: locale)
        return switch git {
        case .modified: String(localized: "Git: modified", bundle: bundle, locale: locale)
        case .new: String(localized: "Git: new", bundle: bundle, locale: locale)
        case .conflict: String(localized: "Git: conflict", bundle: bundle, locale: locale)
        case .ignored: String(localized: "Git: ignored", bundle: bundle, locale: locale)
        case nil: nil
        }
    }

    /// What the pattern's mark means, with the pattern.
    public func patternText(locale: Locale) -> String? {
        pattern.map {
            String(
                localized: "Name pattern: \($0)",
                bundle: Bundle.module.localizationBundle(for: locale), locale: locale)
        }
    }
}
