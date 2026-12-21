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

    /// The most names that do not fit a pattern that are tried for nearly fitting it; in a
    /// folder with more, only names that fit count in a series.
    private static let mostNamesTried = 2_000

    private init(names: [String], stems: [String], kindLanguage: String?) {
        self.names = names
        self.stems = stems
        self.kindLanguage = kindLanguage
    }

    /// The names with each one that nearly fits `template` written right, as its repair
    /// writes it (ADR 0067), so it counts in the series it belongs to (ADR 0064). Made once
    /// for a pattern and a folder, not once per file: every name that does not fit is tried.
    /// The names as they are for a pattern without a series, which reads none of them.
    public func writtenRight(by template: NameTemplate, fixed: [String: String] = [:])
        -> FolderNames
    {
        guard template.continuesASeries else { return self }
        let fits = template.matcher(fixed: fixed)
        let fitting = stems.map(fits)
        // Trying a name takes about a tenth of a millisecond, on the main actor.
        guard fitting.count(where: { !$0 }) <= Self.mostNamesTried else { return self }
        let right = zip(stems, fitting).map { stem, fits in
            fits ? stem : template.correctedName(stem, fixed: fixed) ?? stem
        }
        return FolderNames(names: names, stems: right, kindLanguage: kindLanguage)
    }

    /// These names and `given`, the names proposed for the files before one in a list,
    /// which count as names the folder has, so a series goes on from file to file
    /// (ADR 0064).
    public func adding(_ given: [String]) -> FolderNames {
        guard !given.isEmpty else { return self }
        return FolderNames(
            names: names + given, stems: stems + given.map(ProposedName.stem(of:)),
            kindLanguage: kindLanguage)
    }

    /// The stems of every name but `name`: the names around a file.
    public func stems(besides name: String) -> [String] {
        zip(names, stems).compactMap { $0.0 == name ? nil : $0.1 }
    }
}
