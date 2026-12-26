import Foundation

/// Reads the text of a `NameTemplate`, one character at a time.
struct NameTemplateParser {
    /// A `/` is allowed, because it shows what a `:` is on disk, as in Finder.
    private static let pathSeparators: Set<Character> = [":"]
    private var rest: Substring
    private let fields: [NameTemplate.Field]
    private var required: [NameTemplate.Part] = []
    private var optional: [NameTemplate.Part]?
    /// The parts of a choice of parts being read, and the one being read now.
    private var alternatives: [[NameTemplate.Part]]?
    private var alternative: [NameTemplate.Part] = []
    private var pendingText = ""

    init(text: String, fields: [NameTemplate.Field]) {
        rest = Substring(text)
        self.fields = fields
    }

    /// Returns the parts, or the first problem found.
    mutating func parse() -> Result<[NameTemplate.Part], NameTemplate.Problem> {
        while let character = rest.popFirst() {
            if let problem = read(character) { return .failure(problem) }
        }
        flushText()
        if optional != nil { return .failure(.unbalancedBrackets) }
        if alternatives != nil { return .failure(.unbalancedAngleBrackets) }
        guard required.contains(where: Self.isRequirement) else {
            return .failure(.nothingRequired)
        }
        return .success(required)
    }

    private mutating func read(_ character: Character) -> NameTemplate.Problem? {
        switch character {
        case "{":
            return readField()
        case "}":
            return .unbalancedBraces
        case "[", "]":
            return readOptional(opening: character == "[")
        case "<", ">":
            return readChoice(opening: character == "<")
        case "|" where alternatives != nil:
            return optional == nil ? endAlternative() : .nestedChoiceOfParts
        default:
            if Self.pathSeparators.contains(character) { return .containsPathSeparator }
            pendingText.append(character)
            return nil
        }
    }

    private mutating func readOptional(opening: Bool) -> NameTemplate.Problem? {
        if opening {
            guard optional == nil else { return .nestedOptionalParts }
            flushText()
            optional = []
            return nil
        }
        guard optional != nil else { return .unbalancedBrackets }
        // The text before `]` belongs to the part, so it is added before the part is read.
        flushText()
        let part = optional ?? []
        optional = nil
        guard alternatives != nil else {
            required.append(.optional(part))
            return nil
        }
        // Inside a choice of parts an optional part holds fixed text only (ADR 0064).
        guard NameTemplate.fields(in: part).isEmpty else { return .nestedChoiceOfParts }
        alternative.append(.optional(part))
        return nil
    }

    private mutating func readChoice(opening: Bool) -> NameTemplate.Problem? {
        if opening {
            guard optional == nil, alternatives == nil else { return .nestedChoiceOfParts }
            flushText()
            alternatives = []
            alternative = []
            return nil
        }
        guard alternatives != nil else { return .unbalancedAngleBrackets }
        if optional != nil { return .unbalancedBrackets }
        if let problem = endAlternative() { return problem }
        required.append(.alternatives(alternatives ?? []))
        alternatives = nil
        return nil
    }

    private mutating func endAlternative() -> NameTemplate.Problem? {
        flushText()
        guard !alternative.isEmpty else { return .emptyAlternative }
        alternatives?.append(alternative)
        alternative = []
        return nil
    }

    /// Reads a field, or a choice of fields separated by `|` (ADR 0063).
    private mutating func readField() -> NameTemplate.Problem? {
        guard let end = rest.firstIndex(of: "}") else { return .unbalancedBraces }
        let inner = rest[..<end]
        rest = rest[rest.index(after: end)...]
        var choices: [NameTemplate.Part] = []
        // `|` in a kind's words separates the words, not fields (ADR 0159).
        let pieces =
            takesWords(inner)
            ? [inner] : inner.split(separator: "|", omittingEmptySubsequences: false)
        for piece in pieces {
            switch field(in: piece) {
            case .success(let part): choices.append(part)
            case .failure(let problem): return problem
            }
        }
        flushText()
        append(choices.count == 1 ? choices[0] : .choice(choices))
        return nil
    }

    /// One field with what follows its `:`, as written between braces or between `|`.
    private func field(in text: Substring) -> Result<NameTemplate.Part, NameTemplate.Problem> {
        let pieces = text.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
        let name = String(pieces[0])
        guard !name.isEmpty, name.allSatisfy({ $0.isLetter || $0.isNumber }) else {
            return .failure(.unbalancedBraces)
        }
        let field: NameTemplate.Field
        let after: String?
        switch sourced(name, after: pieces.count > 1 ? String(pieces[1]) : nil) {
        case .success(let found): (field, after) = found
        case .failure(let problem): return .failure(problem)
        }
        switch field.kind {
        case .sequence:
            guard let after else { return .success(.counter(.counting)) }
            guard let series = NameTemplate.Series(after) else { return .failure(.invalidFormat) }
            return .success(.counter(series))
        case .date, .number, .text, .fixed, .year, .documentKind, .period:
            guard let after else { return .success(.field(field, format: nil)) }
            // Only the folder field takes a level; another fixed field takes nothing.
            if field.kind == .fixed, field.name != NameTemplate.Field.folder.name {
                return .failure(.invalidFormat)
            }
            guard let format = NameTemplate.FieldFormat(after, for: field) else {
                return .failure(.invalidFormat)
            }
            return .success(.field(field, format: format))
        }
    }

    /// Whether the braces hold a field whose `:` is followed by words separated by `|`.
    private func takesWords(_ inner: Substring) -> Bool {
        let name = inner.split(separator: ":", maxSplits: 1).first.map(String.init) ?? ""
        let field =
            fields.first { $0.name == name }
            ?? NameTemplate.Field.fromContents.first { $0.name == name }
        return field?.kind == .documentKind && inner.contains(":")
    }

    /// The field of this name, one of the template's or of a document's contents, with its
    /// source when what follows its `:` starts with one, and the rest that follows.
    private func sourced(_ name: String, after: String?)
        -> Result<(NameTemplate.Field, String?), NameTemplate.Problem>
    {
        let named = (fields + NameTemplate.Field.fromContents).filter { $0.name == name }
        guard !named.isEmpty else { return .failure(.unknownField(name)) }
        // The written source decides, also where the module declares a sourced field of
        // this name, as `{year:content}` beside `{year}`.
        guard let written = after, let (source, rest) = Self.source(in: written) else {
            let known = named.first { $0.source == nil } ?? named[0]
            return .success((NameTemplate.Field(name: name, kind: known.kind), after))
        }
        // `{month:content}` is another field than `{month}`, with a kind of its own.
        let known = named.first { $0.source == source } ?? named[0]
        guard known.source == source || source.fits(known.kind) else {
            return .failure(.invalidFormat)
        }
        return .success(
            (NameTemplate.Field(name: name, kind: known.kind, source: source), rest))
    }

    /// A source at the start of what follows a field's `:`, as `content` in
    /// `{date:content:yyyy.MM.dd}`, with what follows it, or nil without one (ADR 0159).
    private static func source(in text: String) -> (NameTemplate.Field.Source, String?)? {
        for source in NameTemplate.Field.Source.allCases {
            if text == source.rawValue { return (source, nil) }
            if text.hasPrefix(source.rawValue + ":") {
                return (source, String(text.dropFirst(source.rawValue.count + 1)))
            }
        }
        return nil
    }

    private mutating func flushText() {
        guard !pendingText.isEmpty else { return }
        append(.text(pendingText))
        pendingText = ""
    }

    private mutating func append(_ part: NameTemplate.Part) {
        if optional != nil {
            optional?.append(part)
        } else if alternatives != nil {
            alternative.append(part)
        } else {
            required.append(part)
        }
    }

    private static func isRequirement(_ part: NameTemplate.Part) -> Bool {
        switch part {
        case .text(let text): !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .field, .choice, .counter, .alternatives: true
        case .optional: false
        }
    }
}
