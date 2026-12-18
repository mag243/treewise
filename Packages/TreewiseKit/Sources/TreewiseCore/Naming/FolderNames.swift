import Foundation

/// The names in a folder without their extensions, split once for every file a review
/// proposes names for there, not once per file.
public struct FolderNames: Hashable, Sendable {
    private let names: [String]
    /// The names without their extensions, in order.
    public let stems: [String]

    /// The folder's names, with their extensions.
    public init(_ names: [String]) {
        self.names = names
        self.stems = names.map(ProposedName.stem(of:))
        self.kindLanguage = DocumentKind.language(ofNames: names)
    }

    /// The language most of the kind words in the names are in; nil when they hold none
    /// (ADR 0171).
    public let kindLanguage: String?

    private init(names: [String], stems: [String], kindLanguage: String?) {
        self.names = names
        self.stems = stems
        self.kindLanguage = kindLanguage
    }

    /// The names with each one that nearly fits `template` written right, as its repair
    /// writes it (ADR 0067), so it counts in the series it belongs to (ADR 0064). Made once
    /// for a pattern and a folder, not once per file: every name that does not fit is tried.
    public func writtenRight(by template: NameTemplate, fixed: [String: String] = [:])
        -> FolderNames
    {
        let fits = template.matcher(fixed: fixed)
        let right = stems.map { stem in
            fits(stem) ? stem : template.correctedName(stem, fixed: fixed) ?? stem
        }
        return FolderNames(names: names, stems: right, kindLanguage: kindLanguage)
    }

    /// The stems of every name but `name`: the names around a file.
    public func stems(besides name: String) -> [String] {
        zip(names, stems).compactMap { $0.0 == name ? nil : $0.1 }
    }
}
