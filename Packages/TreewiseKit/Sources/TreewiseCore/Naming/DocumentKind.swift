import Foundation

/// A kind of document, as `{kind}` writes it (ADR 0159): the add-on that reads contents
/// says which kind a document is, and Treewise writes it in its own words or the user's.
public enum DocumentKind: String, Hashable, Sendable, CaseIterable {
    case invoice, quote, tax, letter

    /// The languages Treewise has words in, the app's (ADR 0017).
    public static let languages = ["en", "nl", "de"]

    /// The words of each kind, by language, the one Treewise writes first.
    private static let table: [DocumentKind: [String: [String]]] = [
        .invoice: ["en": ["Invoice"], "nl": ["Factuur", "Nota"], "de": ["Rechnung"]],
        .quote: [
            "en": ["Quote", "Quotation"], "nl": ["Offerte", "Prijsopgave"],
            "de": ["Angebot", "Kostenvoranschlag"],
        ],
        .tax: [
            "en": ["Assessment", "Tax return"], "nl": ["Aanslag", "Aangifte", "Beschikking"],
            "de": ["Steuerbescheid", "Steuererklärung"],
        ],
        .letter: ["en": ["Letter"], "nl": ["Brief"], "de": ["Schreiben"]],
    ]

    /// The kind's words in a language, the one Treewise writes first; English for a
    /// language it has no words in.
    public func words(in language: String) -> [String] {
        Self.table[self]?[language] ?? Self.table[self]?["en"] ?? []
    }

    /// Its words in every language.
    public var allWords: [String] { Self.languages.flatMap(words(in:)) }

    /// The kind a word names exactly, in any of the languages and any case; nil for a word
    /// that only nearly names one.
    public static func named(exactly word: String) -> DocumentKind? {
        let trimmed = word.trimmingCharacters(in: .whitespaces)
        return allCases.first { kind in
            kind.allWords.contains { $0.caseInsensitiveCompare(trimmed) == .orderedSame }
        }
    }

    /// The kind a word names, in any of the languages, allowing a typo by
    /// `NearlySameText`'s rule; nil for a word Treewise does not know.
    public init?(word: String) {
        let trimmed = word.trimmingCharacters(in: .whitespaces)
        guard
            let kind = Self.named(exactly: trimmed)
                ?? Self.allCases.first(where: { kind in
                    kind.allWords.contains { NearlySameText.matches(trimmed, $0) }
                })
        else { return nil }
        self = kind
    }

    /// The language most of the kind words in `names` are in, by whole words in any case,
    /// a tie going to the first in `languages`; nil when they hold none (ADR 0171).
    public static func language(ofNames names: [String]) -> String? {
        var counts: [String: Int] = [:]
        for name in names {
            let words = name.lowercased().split { !$0.isLetter }.joined(separator: " ")
            let padded = " \(words) "
            for language in languages {
                let found = allCases.flatMap { $0.words(in: language) }.count {
                    padded.contains(" \($0.lowercased()) ")
                }
                counts[language, default: 0] += found
            }
        }
        let most = languages.max { (counts[$0] ?? 0) < (counts[$1] ?? 0) }
        return most.flatMap { (counts[$0] ?? 0) > 0 ? $0 : nil }
    }

    /// The language of the app, when Treewise has words in it, else English.
    public static var appLanguage: String {
        let code = Locale.current.language.languageCode?.identifier ?? "en"
        return languages.contains(code) ? code : "en"
    }
}
