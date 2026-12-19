import Foundation

/// A kind of document, as `{kind}` writes it (ADR 0159): the add-on that reads contents
/// says which kind a document is, and Treewise writes it in its own words or the user's.
public enum DocumentKind: String, Hashable, Sendable, CaseIterable {
    case invoice, quote, tax, letter, contract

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
        .contract: [
            "en": ["Contract", "Agreement"], "nl": ["Contract", "Overeenkomst"],
            "de": ["Vertrag", "Vereinbarung"],
        ],
    ]

    /// The kind's words in a language, the one Treewise writes first; English for a
    /// language it has no words in.
    public func words(in language: String) -> [String] {
        Self.table[self]?[language] ?? Self.table[self]?["en"] ?? []
    }

    /// Its words in every language, a word of two languages once.
    public var allWords: [String] {
        Self.languages.flatMap(words(in:)).reduce(into: []) { words, word in
            if !words.contains(word) { words.append(word) }
        }
    }

    /// Words of their own that are a typo or a cut-off end away from a kind's word, as
    /// `Contact` from `Contract`, in lower case: they name no kind (ADR 0159).
    private static let wordsOfTheirOwn: Set<String> = [
        "contact", "contrast", "contra", "vortrag", "ertrag", "verdrag", "overeenkomstig",
    ]

    /// Treewise's words that are a kind's word in more than one language, in lower case,
    /// which say nothing about the language of a name.
    private static let wordsOfTwoLanguages: Set<String> = {
        let words = allCases.flatMap { kind in
            languages.flatMap { Set(kind.words(in: $0).map { $0.lowercased() }) }
        }
        return Set(words.filter { word in words.count { $0 == word } > 1 })
    }()

    /// The kind a word names exactly, in any of the languages and any case; nil for a word
    /// that only nearly names one.
    public static func named(exactly word: String) -> DocumentKind? {
        let trimmed = word.trimmingCharacters(in: .whitespaces)
        return allCases.first { kind in
            kind.allWords.contains { $0.caseInsensitiveCompare(trimmed) == .orderedSame }
        }
    }

    /// The kind a word names, in any of the languages, allowing a typo by
    /// `NearlySameText`'s rule; nil for a word Treewise does not know, and for a word of
    /// its own that only looks like a kind's.
    public init?(word: String) {
        let trimmed = word.trimmingCharacters(in: .whitespaces)
        if let kind = Self.named(exactly: trimmed) {
            self = kind
            return
        }
        guard !Self.wordsOfTheirOwn.contains(trimmed.lowercased()),
            let kind = Self.allCases.first(where: { kind in
                kind.allWords.contains { NearlySameText.matches(trimmed, $0) }
            })
        else { return nil }
        self = kind
    }

    /// The language most of the kind words in `names` are in, by whole words in any case,
    /// a tie going to the first in `languages`; a word of two languages does not count.
    /// Nil when they hold none (ADR 0171).
    public static func language(ofNames names: [String]) -> String? {
        var counts: [String: Int] = [:]
        for name in names {
            let words = name.lowercased().split { !$0.isLetter }.joined(separator: " ")
            let padded = " \(words) "
            for language in languages {
                let found = allCases.flatMap { $0.words(in: language) }.count {
                    !wordsOfTwoLanguages.contains($0.lowercased())
                        && padded.contains(" \($0.lowercased()) ")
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
