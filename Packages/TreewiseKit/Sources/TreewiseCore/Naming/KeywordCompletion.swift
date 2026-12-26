/// A keyword a field offers while a pattern is typed (ADR 0156): its name, as `date` or
/// `folder:path`, the letter written before its brace, as `Q` of `Q{quarter}`, its formats,
/// and what the list says of it, which Core only carries.
public struct CompletionKeyword: Hashable, Sendable {
    /// The name between the braces.
    public let name: String
    /// The name in full where `name` is its short form, as `date:content` for `date:c`
    /// (ADR 0209).
    public let longName: String?
    /// Written before the brace, as `Q` of `Q{quarter}`; empty for none.
    public let letter: String
    /// The formats it takes after a colon, none for a keyword without formats.
    public let formats: [CompletionFormat]
    /// What it is, as the list says it.
    public let what: String
    /// What it gives today, if anything.
    public let example: String?
    /// The add-on that fills it, when that add-on is off: the list folds such keywords
    /// away at its foot under the add-on's name (ADR 0159).
    public let offAddOn: String?
    /// The names with a source its formats may follow too, as `date:f` and `date:file`.
    public let sourcedNames: [String]

    /// A keyword named `name`.
    public init(
        name: String, longName: String? = nil, letter: String = "",
        formats: [CompletionFormat] = [], what: String = "", example: String? = nil,
        offAddOn: String? = nil, sourcedNames: [String] = []
    ) {
        self.name = name
        self.longName = longName
        self.sourcedNames = sourcedNames
        self.letter = letter
        self.formats = formats
        self.what = what
        self.example = example
        self.offAddOn = offAddOn
    }
}

/// A format a keyword takes after its colon, as `yyyy-MM-dd`, and what it gives today.
public struct CompletionFormat: Hashable, Sendable {
    /// The format as written after the colon.
    public let format: String
    /// The format in full where `format` is its short form, as `yyyy.MM.dd` for `.`
    /// (ADR 0209).
    public let longForm: String?
    /// What it is, as the list says it.
    public let what: String
    /// What it gives today, if anything.
    public let example: String?

    /// The format `format`.
    public init(
        _ format: String, longForm: String? = nil, what: String = "", example: String? = nil
    ) {
        self.format = format
        self.longForm = longForm
        self.what = what
        self.example = example
    }
}

/// The list of keywords for the text before the cursor in a pattern being typed (ADR 0156):
/// after an open brace the keywords whose words start with what was typed, a keyword with
/// formats first as it is and then to choose a format; after a keyword's colon its formats.
/// Places are counted in UTF-16 units, as a text field counts them.
public struct KeywordCompletion: Hashable, Sendable {
    /// A row of the list.
    public enum Row: Hashable, Sendable {
        /// A keyword as it is, as `{date}`.
        case keyword(CompletionKeyword)
        /// A keyword whose format is chosen next, as `{date:…}`.
        case choosingFormat(CompletionKeyword)
        /// A keyword with one of its formats, as `{date:yyyy-MM-dd}`.
        case format(CompletionKeyword, CompletionFormat)

        /// The row as the list shows it.
        public var shown: String {
            switch self {
            case .keyword(let keyword): "{\(keyword.name)}"
            case .choosingFormat(let keyword): "{\(keyword.name):…}"
            case .format(let keyword, let format): "{\(keyword.name):\(format.format)}"
            }
        }
    }

    private static let openBrace = UInt16(UInt8(ascii: "{"))
    private static let closeBrace = UInt16(UInt8(ascii: "}"))
    private static let space = UInt16(UInt8(ascii: " "))
    private static let bar = UInt16(UInt8(ascii: "|"))
    private static let dollar = UInt16(UInt8(ascii: "$"))

    /// The rows, never empty.
    public let rows: [Row]
    /// Where the keyword's open brace is.
    public let start: Int

    /// The list for `text` with the cursor at `cursor`, from `keywords`; nil when the cursor
    /// is in no keyword being typed or no keyword fits. In a command, `isShell`, a brace
    /// after `$` is the shell's (ADR 0155).
    public init?(text: String, cursor: Int, keywords: [CompletionKeyword], isShell: Bool = false) {
        guard let (open, typed) = Self.typed(in: text, cursor: cursor) else { return nil }
        if isShell, open > 0, Array(text.utf16)[open - 1] == Self.dollar { return nil }
        let rows = Self.rows(for: typed, keywords: keywords)
        guard !rows.isEmpty else { return nil }
        self.rows = rows
        start = open
    }

    /// `text` with `row` written in place of the keyword being typed, and where the cursor
    /// goes: after the keyword, or after its colon for a format to choose.
    public func writing(_ row: Row, in text: String) -> (text: String, cursor: Int) {
        let units = Array(text.utf16)
        let end: Int
        var written: String
        switch row {
        case .choosingFormat(let keyword):
            end = Self.typedEnd(in: units, from: start, closing: false)
            written = Self.letter(of: keyword, before: start, in: units) + "{\(keyword.name):"
        case .keyword(let keyword):
            end = Self.typedEnd(in: units, from: start, closing: true)
            written = Self.letter(of: keyword, before: start, in: units) + row.shown
        case .format:
            end = Self.typedEnd(in: units, from: start, closing: true)
            written = row.shown
        }
        // Before a choice's next field, the choice keeps its own closing brace.
        if end < units.count, units[end] == Self.bar, written.hasSuffix("}") {
            written.removeLast()
        }
        let before = String(decoding: Array(units[..<start]), as: UTF16.self)
        let after = String(decoding: Array(units[end...]), as: UTF16.self)
        return (before + written + after, start + written.utf16.count)
    }

    /// `text` with the format being typed taken away and the keyword closed as it is, as
    /// when the list of formats is closed; nil when the cursor is in no format, as after the
    /// colon of `{folder:path}`, which is a keyword of `keywords` and no format.
    public static func leavingFormat(in text: String, cursor: Int, keywords: [CompletionKeyword])
        -> (text: String, cursor: Int)?
    {
        guard let (open, typed) = typed(in: text, cursor: cursor),
            let colon = typed.lastIndex(of: ":"),
            keyword(named: typed[..<colon].lowercased(), in: keywords) != nil
        else { return nil }
        let units = Array(text.utf16)
        let keyword = open + 1 + typed[..<colon].utf16.count
        let end = typedEnd(in: units, from: open, closing: true)
        let before = String(decoding: Array(units[..<keyword]), as: UTF16.self)
        let after = String(decoding: Array(units[end...]), as: UTF16.self)
        return (before + "}" + after, keyword + 1)
    }

    /// The open brace before `cursor` and what was typed after it, when that is a keyword
    /// being typed: no closing brace, space or other brace between.
    private static func typed(in text: String, cursor: Int) -> (Int, String)? {
        let units = Array(text.utf16)
        guard cursor <= units.count else { return nil }
        var index = cursor - 1
        while index >= 0 {
            let unit = units[index]
            if unit == Self.openBrace { break }
            if unit == Self.closeBrace || unit == Self.space || unit == Self.bar { return nil }
            index -= 1
        }
        guard index >= 0 else { return nil }
        let typed = Array(units[(index + 1)..<cursor])
        return (index, String(decoding: typed, as: UTF16.self))
    }

    /// The rows for what is typed after the brace. After a keyword's last colon come the
    /// longer keywords it starts, as `{date:c}` after `{date:` (ADR 0159), then the
    /// keyword's formats; each in full once more than its short form is typed (ADR 0209).
    private static func rows(for typed: String, keywords: [CompletionKeyword]) -> [Row] {
        let lowered = typed.lowercased()
        if let colon = lowered.lastIndex(of: ":"),
            let keyword = keyword(named: String(lowered[..<colon]), in: keywords)
        {
            let part = String(lowered[lowered.index(after: colon)...])
            let longer = keywords.filter { $0.name != keyword.name }
                .compactMap { $0.startingWith(lowered) }
            return longer.flatMap(keywordRows)
                + keyword.formats.compactMap { $0.startingWith(part) }
                .map { .format(keyword, $0) }
        }
        return keywords.filter { keyword in
            let name = keyword.name.lowercased()
            return name.hasPrefix(lowered)
                || name.split(separator: ":").contains { $0.hasPrefix(lowered) }
        }
        .flatMap(keywordRows)
    }

    /// A keyword's row, and a row to choose its format when it has formats.
    private static func keywordRows(_ keyword: CompletionKeyword) -> [Row] {
        keyword.formats.isEmpty
            ? [.keyword(keyword)] : [.keyword(keyword), .choosingFormat(keyword)]
    }

    /// Where what is typed from the brace at `start` ends: past the next closing brace when
    /// `closing` and one follows before a space or another brace, else at the first of those.
    private static func typedEnd(in units: [UInt16], from start: Int, closing: Bool) -> Int {
        var index = start + 1
        while index < units.count {
            let unit = units[index]
            if unit == Self.closeBrace { return closing ? index + 1 : index }
            if unit == Self.openBrace || unit == Self.space || unit == Self.bar { return index }
            index += 1
        }
        return index
    }

    /// The keyword's letter, unless it stands before the brace already.
    private static func letter(of keyword: CompletionKeyword, before start: Int, in units: [UInt16])
        -> String
    {
        let letter = Array(keyword.letter.utf16)
        guard !letter.isEmpty, start >= letter.count else { return keyword.letter }
        return Array(units[(start - letter.count)..<start]) == letter ? "" : keyword.letter
    }
}
