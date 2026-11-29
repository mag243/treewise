/// The programs a command starts, which Treewise asks the user's shell for, so a command
/// whose tool is not installed on this Mac is not offered (ADR 0155).
extension CommandText {
    /// The words where a command starts, as the shell reads them, each once: the first, and
    /// the first after `&&`, `||`, `;`, `|`, `&`, a new line or a parenthesis, past
    /// `NAME=value` settings and words such as `if`. A word that holds a keyword, `$`, a
    /// backtick or a parenthesis, starts with `-` or `~`, or is a path that is not absolute,
    /// is left out: checking it would mean running part of the command, or depends on the
    /// folder it runs in.
    public var programs: [String] {
        var words = CommandWords(text: text, keywords: marks.map(\.range))
        words.read()
        var seen: Set<String> = []
        return words.programs.filter { seen.insert($0).inserted }
    }
}

/// Splits a command's text into words as the shell does, keeping the words where a command
/// starts.
private struct CommandWords {
    /// Words after which the next word still starts a command.
    private static let reserved: Set<String> = [
        "if", "then", "else", "elif", "fi", "do", "done", "while", "until", "!", "{", "}", "time",
    ]
    private static let separators: Set<Character> = [";", "|", "&", "\n", "(", ")"]
    private static let expansions: Set<Character> = ["$", "`", "(", ")"]

    let text: String
    let keywords: [Range<String.Index>]
    private(set) var programs: [String] = []
    private var word = ""
    private var wordStart: String.Index?
    private var hasWord = false
    private var uncheckable = false
    private var atCommand = true
    private var quote: Character?

    init(text: String, keywords: [Range<String.Index>]) {
        self.text = text
        self.keywords = keywords
    }

    mutating func read() {
        var index = text.startIndex
        while index < text.endIndex {
            let character = text[index]
            let next = text.index(after: index)
            if quote == nil, character.isWhitespace, character != "\n" {
                endWord(at: index)
            } else if quote == nil, Self.separators.contains(character) {
                endWord(at: index)
                atCommand = true
            } else if quote != "'", let end = substitutionEnd(at: index) {
                // `$(…)` and `…`: the commands in it are part of this word, never checked.
                begin(at: index)
                uncheckable = true
                index = end
                continue
            } else if character == "\\", quote != "'", next < text.endIndex {
                add(text[next], at: index)
                index = text.index(after: next)
                continue
            } else if character == "'" || character == "\"", quote == nil || quote == character {
                quote = quote == nil ? character : nil
                begin(at: index)
            } else {
                if quote != "'", Self.expansions.contains(character) { uncheckable = true }
                add(character, at: index)
            }
            index = next
        }
        endWord(at: text.endIndex)
    }

    /// Where a command substitution that starts at `index` ends, after its `)` or closing
    /// backtick, or the text's end; nil when none starts there.
    private func substitutionEnd(at index: String.Index) -> String.Index? {
        let next = text.index(after: index)
        if text[index] == "`" {
            return text[next...].firstIndex(of: "`").map(text.index(after:)) ?? text.endIndex
        }
        guard text[index] == "$", next < text.endIndex, text[next] == "(" else { return nil }
        var depth = 0
        var position = next
        while position < text.endIndex {
            if text[position] == "(" { depth += 1 }
            if text[position] == ")" {
                depth -= 1
                if depth == 0 { return text.index(after: position) }
            }
            position = text.index(after: position)
        }
        return text.endIndex
    }

    private mutating func begin(at index: String.Index) {
        if !hasWord { wordStart = index }
        hasWord = true
    }

    private mutating func add(_ character: Character, at index: String.Index) {
        begin(at: index)
        word.append(character)
    }

    private mutating func endWord(at end: String.Index) {
        defer {
            word = ""
            hasWord = false
            uncheckable = false
            wordStart = nil
        }
        guard hasWord, atCommand, let start = wordStart else { return }
        if Self.isSetting(word) || Self.reserved.contains(word) { return }
        atCommand = false
        let holdsKeyword = keywords.contains { $0.overlaps(start..<end) }
        let relativePath = word.contains("/") && !word.hasPrefix("/")
        let unusual = word.isEmpty || word.hasPrefix("~") || word.hasPrefix("-")
        if uncheckable || holdsKeyword || relativePath || unusual {
            return
        }
        programs.append(word)
    }

    /// Whether `word` is `NAME=value`, which sets a variable for the command after it.
    private static func isSetting(_ word: String) -> Bool {
        guard let equals = word.firstIndex(of: "="), equals != word.startIndex else { return false }
        let name = word[..<equals]
        return name.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_") }
            && !(name.first?.isNumber ?? true)
    }
}
