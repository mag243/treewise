import Foundation
import TreewiseCore

/// What Treewise keeps for a folder that its icon has a mark for: its name pattern (ADR 0195)
/// and the template it is linked to (ADR 0206).
public struct FolderMark: Hashable, Sendable {
    /// The two pictures, of which one shows.
    public enum Kind: Hashable, Sendable {
        case pattern, template
    }

    /// The pattern kept for the folder.
    public let pattern: String?
    /// The name of the template the folder is linked to.
    public let template: String?

    /// The mark of a folder with a pattern, a template or both.
    public init(pattern: String? = nil, template: String? = nil) {
        self.pattern = pattern
        self.template = template
    }

    /// The picture that shows: the template's where there is both; nil without either.
    public var shows: Kind? { template != nil ? .template : pattern != nil ? .pattern : nil }
}

/// The marks on an item's icon and what they mean, for its tooltip and VoiceOver (ADR 0195).
public struct IconMarks: Hashable, Sendable {
    /// The item's git state; an ignored item's icon is dimmed (ADR 0149).
    public let git: GitItemState?
    /// What is kept for the folder.
    public let folder: FolderMark?

    /// Creates the marks of an item.
    public init(git: GitItemState? = nil, folder: FolderMark? = nil) {
        self.git = git
        self.folder = folder
    }

    /// A line for each mark, git's first; nil without marks.
    public func text(locale: Locale) -> String? {
        let lines = [gitText(locale: locale), folderText(locale: locale)].compactMap(\.self)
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

    /// What the folder's mark means: a line for the template and one for the pattern.
    public func folderText(locale: Locale) -> String? {
        let bundle = Bundle.module.localizationBundle(for: locale)
        let template = folder?.template.map {
            String(localized: "Follows template “\($0)”", bundle: bundle, locale: locale)
        }
        let pattern = folder?.pattern.map {
            String(localized: "Name pattern: \($0)", bundle: bundle, locale: locale)
        }
        let lines = [template, pattern].compactMap(\.self)
        return lines.isEmpty ? nil : lines.joined(separator: "\n")
    }
}
