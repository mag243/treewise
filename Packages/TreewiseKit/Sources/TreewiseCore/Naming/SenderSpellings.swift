import Foundation

/// The right spelling of each sender a folder knows (ADR 0171): the one the user kept, as a
/// sender name in the Recognition list, else the documents'. Written in capitals and small
/// letters beats all capitals, which says nothing about case; where documents disagree, the
/// spelling most of them give wins, and on a tie there is none. A legal form is never part
/// of a spelling.
public struct SenderSpellings: Hashable, Sendable {
    /// A sender's right spelling.
    public struct Spelling: Hashable, Sendable {
        /// The spelling, without a legal form.
        public let text: String
        /// Whether it says which letters are capitals: not when it is all capitals.
        public let saysCase: Bool
        /// Whether the user kept it: then it also says where its words break, which a
        /// document's form with fewer words, as a web address, does not.
        public let isKept: Bool
    }

    /// The legal forms left out of a spelling, compared in small letters without dots.
    static let legalForms: Set<String> = [
        "bv", "nv", "vof", "cv", "bvba", "gmbh", "ag", "kg", "ohg", "ltd", "plc", "llc", "inc",
        "corp", "sa", "sarl", "srl", "spa",
    ]

    /// Each sender's spelling by its key; nil where documents tie.
    private var spellings: [String: Spelling?] = [:]

    /// Spellings from the sender names the user kept, which give a sender as the document
    /// writes it the files' name, and what the folder's documents gave.
    public init(kept: [RecognitionList.Sender] = [], documents: [String] = []) {
        var forms: [String: [String: Int]] = [:]
        for document in documents {
            let text = Self.withoutLegalForm(document)
            guard !Self.key(text).isEmpty else { continue }
            forms[Self.key(text), default: [:]][text, default: 0] += 1
        }
        for (key, counted) in forms { spellings[key] = Self.chosen(counted) }
        for sender in kept {
            let text = Self.withoutLegalForm(sender.inNames)
            guard !Self.key(text).isEmpty else { continue }
            let spelling = Spelling(text: text, saysCase: true, isKept: true)
            spellings[Self.key(text)] = spelling
            if !Self.key(sender.inDocument).isEmpty {
                spellings[Self.key(sender.inDocument)] = spelling
            }
        }
    }

    /// Whether it knows no sender.
    public var isEmpty: Bool { spellings.isEmpty }

    /// The right spelling of the sender whose key is `key`, or nearly it by a typo; nil when
    /// it knows none, or its documents tie.
    func spelling(nearly key: String) -> Spelling? {
        if let found = spellings[key] { return found }
        let near = spellings.keys.sorted().first { NearlySameText.isTypo(key, of: $0) }
        return near.flatMap { spellings[$0] ?? nil }
    }

    /// The right spelling of a sender that starts, in whole words, with what `key` is the
    /// key of, and is longer; nil when none or more than one does.
    func spelling(startingWith key: String) -> Spelling? {
        let found = spellings.compactMap { entry -> Spelling? in
            guard let spelling = entry.value, entry.key != key else { return nil }
            let words = spelling.text.split(separator: " ").map(String.init)
            let starts = (1..<max(words.count, 1)).contains {
                Self.key(words.prefix($0).joined(separator: " ")) == key
            }
            return starts ? spelling : nil
        }
        return found.count == 1 ? found[0] : nil
    }

    /// The right spelling of the sender `value` names with the same letters, where it says
    /// which letters are capitals and differs from `value`; nil otherwise, and where a
    /// documents' spelling would join words of `value`. A value an add-on gives for a new
    /// name is written with it, as the folder's repairs are (ADR 0171).
    public func rightSpelling(of value: String) -> String? {
        let words = { (text: String) in text.split(separator: " ").count }
        guard let found = spellings[Self.key(value)], let spelling = found, spelling.saysCase,
            spelling.text != value, spelling.isKept || words(spelling.text) >= words(value)
        else { return nil }
        return spelling.text
    }

    /// Whether two spellings are of one sender: the same letters and digits, whatever their
    /// case, punctuation and legal form.
    public static func sameSender(_ one: String, _ other: String) -> Bool {
        key(one) == key(other)
    }

    /// `text` in small letters with only its letters and digits, without a legal form: what
    /// says which sender it is.
    static func key(_ text: String) -> String {
        String(withoutLegalForm(text).lowercased().filter { $0.isLetter || $0.isNumber })
    }

    /// `text` without the legal forms at its end, and without what stood between them.
    static func withoutLegalForm(_ text: String) -> String {
        var words = text.split(separator: " ").map(String.init)
        while words.count > 1, let last = words.last, isLegalForm(last) { words.removeLast() }
        return words.joined(separator: " ").trimmingCharacters(in: CharacterSet(charactersIn: ","))
    }

    /// Whether a word is a legal form, as `B.V.` or `GmbH`.
    static func isLegalForm(_ word: String) -> Bool {
        legalForms.contains(word.lowercased().filter { $0.isLetter })
    }

    private static func chosen(_ counted: [String: Int]) -> Spelling? {
        let saysCase = { (text: String) in text != text.uppercased() }
        let mixed = counted.filter { saysCase($0.key) }
        let pool = mixed.isEmpty ? counted : mixed
        guard let most = pool.values.max() else { return nil }
        let top = pool.filter { $0.value == most }.map(\.key)
        guard top.count == 1 else { return nil }
        return Spelling(text: top[0], saysCase: saysCase(top[0]), isKept: false)
    }
}
