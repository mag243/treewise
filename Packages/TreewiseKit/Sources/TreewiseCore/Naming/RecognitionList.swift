import Foundation

/// The words the user adds to what the reading of documents looks for, and the names their
/// files give senders, for the whole Mac (ADR 0159). Words only, never patterns, so a word
/// cannot make reading slow.
///
/// Invariant: every word and name is trimmed and not empty, and a field, a kind or the
/// senders hold each word or document form once, whatever its case.
public struct RecognitionList: Hashable, Sendable, Codable {
    /// A field the user's words come before, as `Fact.nr.` before `{number}`.
    public enum Field: String, CaseIterable, Hashable, Sendable {
        case number, subject, date
    }

    /// A sender as a document writes it, and the name the files give it.
    public struct Sender: Hashable, Sendable, Codable {
        public let inDocument: String
        public let inNames: String

        /// Creates a sender name.
        public init(inDocument: String, inNames: String) {
            self.inDocument = inDocument
            self.inNames = inNames
        }
    }

    /// A word, which a later version may mark as learned from the user's corrections.
    private struct Word: Hashable, Sendable, Codable {
        let text: String
    }

    private var fieldWords: [String: [Word]] = [:]
    private var kindWords: [String: [Word]] = [:]
    /// The sender names, in the order added.
    public private(set) var senders: [Sender] = []
    /// The languages of documents the user turned off (ADR 0162), by language code.
    public private(set) var turnedOffLanguages: Set<String> = []

    /// Creates an empty list.
    public init() {}

    /// The user's words for `field`, in the order added.
    public func words(for field: Field) -> [String] {
        fieldWords[field.rawValue]?.map(\.text) ?? []
    }

    /// The user's words for `kind`, in the order added.
    public func words(for kind: DocumentKind) -> [String] {
        kindWords[kind.rawValue]?.map(\.text) ?? []
    }

    /// Turns reading documents in a language on or off (ADR 0162).
    public mutating func setLanguage(_ code: String, on: Bool) {
        if on { turnedOffLanguages.remove(code) } else { turnedOffLanguages.insert(code) }
    }

    /// Whether it holds no word and no sender name.
    public var isEmpty: Bool { wordCount == 0 && senders.isEmpty }
    /// How many words it holds, of fields and kinds.
    public var wordCount: Int {
        (Array(fieldWords.values) + Array(kindWords.values)).reduce(0) { $0 + $1.count }
    }
    /// How many sender names it holds.
    public var senderCount: Int { senders.count }

    /// Adds `word` to `field`; false when it is empty or already there.
    @discardableResult
    public mutating func add(_ word: String, to field: Field) -> Bool {
        Self.add(word, to: &fieldWords, key: field.rawValue)
    }

    /// Removes `word` from `field`, whatever its case.
    public mutating func remove(_ word: String, from field: Field) {
        Self.remove(word, from: &fieldWords, key: field.rawValue)
    }

    /// Adds `word` to `kind`; false when it is empty or already there.
    @discardableResult
    public mutating func add(_ word: String, to kind: DocumentKind) -> Bool {
        Self.add(word, to: &kindWords, key: kind.rawValue)
    }

    /// Removes `word` from `kind`, whatever its case.
    public mutating func remove(_ word: String, from kind: DocumentKind) {
        Self.remove(word, from: &kindWords, key: kind.rawValue)
    }

    /// Adds a sender name; false when either form is empty or the document's form is
    /// already there.
    @discardableResult
    public mutating func addSender(inDocument: String, inNames: String) -> Bool {
        let document = Self.trimmed(inDocument)
        let names = Self.trimmed(inNames)
        guard !document.isEmpty, !names.isEmpty,
            !senders.contains(where: { Self.same($0.inDocument, document) })
        else { return false }
        senders.append(Sender(inDocument: document, inNames: names))
        return true
    }

    /// Gives the files of a sender as the document writes it this name, adding the sender
    /// name or changing the one of that document form (ADR 0171); nothing when either form
    /// is empty.
    public mutating func setSender(inDocument: String, inNames: String) {
        let document = Self.trimmed(inDocument)
        let names = Self.trimmed(inNames)
        guard !document.isEmpty, !names.isEmpty else { return }
        if let index = senders.firstIndex(where: { Self.same($0.inDocument, document) }) {
            senders[index] = Sender(inDocument: senders[index].inDocument, inNames: names)
        } else {
            senders.append(Sender(inDocument: document, inNames: names))
        }
    }

    /// Removes the sender name of this document form, whatever its case.
    public mutating func removeSender(inDocument: String) {
        senders.removeAll { Self.same($0.inDocument, Self.trimmed(inDocument)) }
    }

    /// A short text that changes whenever a word or a sender name does, and is the same
    /// for the same list on every device: a cache keeps what was read with it (ADR 0059).
    public var digest: String {
        let parts =
            Field.allCases.map { "f:\($0.rawValue)=" + words(for: $0).joined(separator: "\u{1F}") }
            + DocumentKind.allCases.map {
                "k:\($0.rawValue)=" + words(for: $0).joined(separator: "\u{1F}")
            }
            + senders.map { "s:\($0.inDocument)\u{1F}\($0.inNames)" }
        // FNV-1a over the UTF-8 bytes: stable across launches, unlike `hashValue`.
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in parts.joined(separator: "\u{1E}").utf8 {
            hash = (hash ^ UInt64(byte)) &* 0x0000_0100_0000_01B3
        }
        return String(hash, radix: 16)
    }

    private enum CodingKeys: String, CodingKey {
        case words, kinds, senders, languagesOff
    }

    /// Reads a list, leaving out what this version does not know.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        fieldWords = try container.decodeIfPresent([String: [Word]].self, forKey: .words) ?? [:]
        kindWords = try container.decodeIfPresent([String: [Word]].self, forKey: .kinds) ?? [:]
        senders = try container.decodeIfPresent([Sender].self, forKey: .senders) ?? []
        turnedOffLanguages =
            try container.decodeIfPresent(Set<String>.self, forKey: .languagesOff) ?? []
    }

    /// Writes the list.
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(fieldWords, forKey: .words)
        try container.encode(kindWords, forKey: .kinds)
        try container.encode(senders, forKey: .senders)
        if !turnedOffLanguages.isEmpty {
            try container.encode(turnedOffLanguages.sorted(), forKey: .languagesOff)
        }
    }

    private static func add(_ word: String, to table: inout [String: [Word]], key: String) -> Bool {
        let text = trimmed(word)
        let words = table[key] ?? []
        guard !text.isEmpty, !words.contains(where: { same($0.text, text) }) else { return false }
        table[key] = words + [Word(text: text)]
        return true
    }

    private static func remove(_ word: String, from table: inout [String: [Word]], key: String) {
        table[key]?.removeAll { same($0.text, trimmed(word)) }
        if table[key]?.isEmpty == true { table[key] = nil }
    }

    private static func trimmed(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func same(_ first: String, _ second: String) -> Bool {
        first.caseInsensitiveCompare(second) == .orderedSame
    }
}
