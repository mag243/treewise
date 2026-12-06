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

    /// The stems of every name but `name`: the names around a file.
    public func stems(besides name: String) -> [String] {
        zip(names, stems).compactMap { $0.0 == name ? nil : $0.1 }
    }
}
