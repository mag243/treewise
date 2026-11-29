/// The text of a user's command, read for its keywords in the form of the name patterns,
/// `{field}` or `{field:format}` (ADR 0155). Braces the shell uses stay text: `${HOME}`,
/// `{a,b}`, `{}`, and inside quotes anything but a known keyword.
public struct CommandText: Hashable, Sendable {
    /// Why a command cannot run as written.
    public enum Problem: Error, Hashable, Sendable {
        /// A word in braces that is no keyword, as written, such as `{name}`.
        case unknownKeyword(String)
        /// A keyword with a format it does not take, as written, such as `{folder:2}`.
        case invalidFormat(String)
        /// A keyword inside the user's own quotes, as written: Treewise quotes it itself, and
        /// its quotes would end the user's.
        case keywordInQuotes(String)
        /// A quote that is not closed.
        case unclosedQuote
    }

    /// Where a keyword is in the text, for showing it in its colour.
    public struct Mark: Hashable, Sendable {
        /// What a keyword stands for.
        public enum Kind: Hashable, Sendable {
            case folder, selection, repository, date
            /// A word in braces that is a problem.
            case problem
        }

        /// What the keyword stands for.
        public let kind: Kind
        /// The keyword with its braces.
        public let range: Range<String.Index>
    }

    /// A keyword and what it is filled in with.
    enum Keyword: Hashable, Sendable {
        case folder(path: Bool)
        case selection(path: Bool)
        case repository(path: Bool)
        case date(DateTemplate)
        case year(twoDigits: Bool)
    }

    enum Piece: Hashable, Sendable {
        case text(String)
        case keyword(Keyword)
    }

    /// The text as the user wrote it.
    public let text: String
    /// The first problem, or nil when it can run.
    public let problem: Problem?
    /// The keywords, problems among them, in the order they are written.
    public let marks: [Mark]
    let pieces: [Piece]

    /// Reads `text`.
    public init(_ text: String) {
        var reader = CommandTextReader(text: text)
        reader.read()
        self.text = text
        problem = reader.problem
        marks = reader.marks
        pieces = reader.pieces
    }

    /// Whether it takes the selection, so it runs only with something selected.
    public var usesSelection: Bool {
        pieces.contains { if case .keyword(.selection) = $0 { true } else { false } }
    }

    /// Whether it takes the repository, so it runs only inside one.
    public var usesRepository: Bool {
        pieces.contains { if case .keyword(.repository) = $0 { true } else { false } }
    }
}

/// Reads a command's text one character at a time, keeping track of the shell's quotes.
private struct CommandTextReader {
    private static let keywordNames: Set<String> = ["folder", "selection", "repo", "date", "year"]
    private static let pathFormat = "path"
    private static let twoDigitFormat = "yy"

    let text: String
    private var index: String.Index
    /// The quote the text is inside of, `'` or `"`.
    private var quote: Character?
    private var pending = ""
    private(set) var pieces: [CommandText.Piece] = []
    private(set) var marks: [CommandText.Mark] = []
    private(set) var problem: CommandText.Problem?

    init(text: String) {
        self.text = text
        index = text.startIndex
    }

    mutating func read() {
        while index < text.endIndex {
            let character = text[index]
            switch character {
            case "\\" where quote != "'":
                // The next character is the shell's, whatever it is.
                take(2)
            case "'", "\"":
                if quote == nil { quote = character } else if quote == character { quote = nil }
                take(1)
            case "$" where text[text.index(after: index)...].hasPrefix("{"):
                take(2)
            case "{":
                if !readKeyword() { take(1) }
            default:
                take(1)
            }
        }
        flush()
        if quote != nil { report(.unclosedQuote) }
    }

    /// Adds up to `count` characters to the text read.
    private mutating func take(_ count: Int) {
        let end = text.index(index, offsetBy: count, limitedBy: text.endIndex) ?? text.endIndex
        pending += text[index..<end]
        index = end
    }

    /// Reads a keyword at `{`; false when what follows is the shell's own.
    private mutating func readKeyword() -> Bool {
        let opening = index
        let inner = text.index(after: opening)
        guard let closing = text[inner...].firstIndex(of: "}") else { return false }
        let content = text[inner..<closing]
        let parts = content.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
        let name = String(parts[0])
        guard !name.isEmpty, name.allSatisfy({ $0.isASCII && $0.isLetter }) else { return false }
        let known = Self.keywordNames.contains(name)
        // Inside quotes only a keyword is Treewise's; `awk '{print}'` is the shell's.
        guard known || quote == nil else { return false }
        let range = opening..<text.index(after: closing)
        let written = String(text[range])
        index = range.upperBound
        let keyword = known ? Self.keyword(name, parts.count > 1 ? String(parts[1]) : nil) : nil
        if let keyword, quote == nil {
            flush()
            pieces.append(.keyword(keyword))
            marks.append(CommandText.Mark(kind: Self.kind(of: keyword), range: range))
            return true
        }
        if !known {
            report(.unknownKeyword(written))
        } else if quote != nil {
            report(.keywordInQuotes(written))
        } else {
            report(.invalidFormat(written))
        }
        marks.append(CommandText.Mark(kind: .problem, range: range))
        pending += written
        return true
    }

    private static func keyword(_ name: String, _ format: String?) -> CommandText.Keyword? {
        switch name {
        case "folder": pathKeyword(format) { .folder(path: $0) }
        case "selection": pathKeyword(format) { .selection(path: $0) }
        case "repo": pathKeyword(format) { .repository(path: $0) }
        case "date":
            format.map { DateTemplate($0).map(CommandText.Keyword.date) } ?? .date(.standard)
        case "year":
            format.map { $0 == twoDigitFormat ? .year(twoDigits: true) : nil }
                ?? .year(twoDigits: false)
        default: nil
        }
    }

    /// A keyword that takes `path` or no format.
    private static func pathKeyword(
        _ format: String?, _ keyword: (Bool) -> CommandText.Keyword
    ) -> CommandText.Keyword? {
        switch format {
        case nil: keyword(false)
        case pathFormat?: keyword(true)
        default: nil
        }
    }

    private static func kind(of keyword: CommandText.Keyword) -> CommandText.Mark.Kind {
        switch keyword {
        case .folder: .folder
        case .selection: .selection
        case .repository: .repository
        case .date, .year: .date
        }
    }

    private mutating func report(_ found: CommandText.Problem) {
        if problem == nil { problem = found }
    }

    private mutating func flush() {
        guard !pending.isEmpty else { return }
        pieces.append(.text(pending))
        pending = ""
    }
}
