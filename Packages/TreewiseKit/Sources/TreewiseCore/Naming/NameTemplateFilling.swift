import Foundation

/// How a template writes values and recognizes names.
extension NameTemplate {
    /// The template with each choice of parts resolved to one of its parts.
    struct Variant: Hashable, Sendable {
        let parts: [Part]
        /// Whether every chosen part holds fixed text, so it says something of its own.
        let hasFixedText: Bool
    }

    /// The names of the groups a pattern captures, each for its first field.
    static let dateGroup = "date"
    static let yearGroup = "year"
    static let seqGroup = "seq"
    /// Which groups a pattern captures: a named group for the first date, year and
    /// sequence, or a plain group for every field a module or the series fills.
    struct Capture {
        var named: Set<String> = []
        let everyField: Bool
        /// With `everyField`, the field each plain group stands for, in the order of the groups.
        var keys: [String] = []
        /// The field a choice of fields counts as while it is built: its first.
        var tokenKey: String?
        /// For a name that nearly fits, the text each loose group should hold, in the
        /// order of the groups; nil when fixed text has to be there exactly.
        var loose: [String]?
        /// The length each loose group takes, when it is tried with lengths.
        var looseLengths: [Int] = []
        /// The groups of the series whose expression fits more numbers than they give, by
        /// which a match is checked (ADR 0182).
        var checked: [CheckedSeries] = []

        /// Notes a plain group for `field`, or for the choice it belongs to.
        mutating func addGroup(for field: String) {
            keys.append(tokenKey ?? field)
        }
    }

    /// A regular expression that fits nothing.
    private static let matchNothing = "(?!)"

    /// Every way to resolve the template's choices of parts, in the order they are written.
    var variants: [Variant] {
        parts.reduce([Variant(parts: [], hasFixedText: true)]) { variants, part in
            guard case .alternatives(let alternatives) = part else {
                return variants.map {
                    Variant(parts: $0.parts + [part], hasFixedText: $0.hasFixedText)
                }
            }
            return variants.flatMap { variant in
                alternatives.map { alternative in
                    Variant(
                        parts: variant.parts + alternative,
                        hasFixedText: variant.hasFixedText && Self.holdsFixedText(alternative))
                }
            }
        }
    }

    private static func holdsFixedText(_ parts: [Part]) -> Bool {
        parts.contains { part in
            if case .text(let text) = part {
                return !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            }
            return false
        }
    }

    /// The parts written with these values. An optional part without a field is written only
    /// when `current`, the item's name, holds its text (ADR 0064).
    /// Where `{text}` stands side by side with another field, with only spaces and
    /// punctuation between them, the second leaves out what repeats the end of the first,
    /// and goes with what stood between them when it repeats all of it; `{text}` leaves out
    /// at its start what a field written before it says, where a mark follows (ADR 0165).
    static func fill(
        _ parts: [Part], with values: [String: Value], current: String, leavingGaps: Bool
    ) -> String? {
        var result = ""
        var seam: Seam?
        var written: [String] = []
        for part in parts {
            guard var filled = fill(part, with: values, current: current, leavingGaps: leavingGaps)
            else {
                guard leavingGaps else { return nil }
                result += gap
                seam = nil
                continue
            }
            guard case .field(let field, _) = part else {
                result += filled
                if case .text(let text) = part, !holdsWordCharacters(text) { continue }
                seam = nil
                continue
            }
            if field.name == restOfNameField { filled = withoutLeading(written, in: filled) }
            if let previous = seam, isRepeatSeam(previous.field, field.name) {
                filled = withoutRepeat(of: previous.value, in: filled)
                if filled.isEmpty { result = String(result.prefix(previous.end)) }
            }
            result += filled
            written.append(filled)
            seam =
                filled.isEmpty
                ? seam.map { Seam(field: $0.field, value: $0.value, end: result.count) }
                : Seam(field: field.name, value: filled, end: result.count)
        }
        return result
    }

    /// One part written with these values; nil when a field it needs has none.
    private static func fill(
        _ part: Part, with values: [String: Value], current: String, leavingGaps: Bool
    ) -> String? {
        switch part {
        case .text(let text):
            return text
        case .field(let field, let format):
            return write(values[key(of: field, format: format)], for: field, format: format)
        case .counter:
            return write(values[Field.seq.name], for: Field.seq, format: nil)
        case .choice(let alternatives):
            return
                alternatives.lazy.compactMap {
                    fill([$0], with: values, current: current, leavingGaps: false)
                }
                .first
        case .alternatives(let all):
            return all.first.flatMap {
                fill($0, with: values, current: current, leavingGaps: leavingGaps)
            }
        case .optional(let inner):
            return fillOptional(inner, with: values, current: current)
        }
    }

    /// Whether `text` holds a letter or a digit.
    private static func holdsWordCharacters(_ text: String) -> Bool {
        text.contains { $0.isLetter || $0.isNumber }
    }

    private static func fillOptional(
        _ inner: [Part], with values: [String: Value], current: String
    ) -> String {
        guard fields(in: inner).isEmpty else {
            return fill(inner, with: values, current: current, leavingGaps: false) ?? ""
        }
        let text = inner.map { part in
            if case .text(let text) = part { return text }
            return ""
        }.joined()
        return holds(current, text) ? text : ""
    }

    /// Whether `name` holds `text`, without the spaces and punctuation at its ends, as whole
    /// words and ignoring case and accents. Text without letters or digits is held by no name.
    static func holds(_ name: String, _ text: String) -> Bool {
        let core = text.trimmingCharacters(
            in: .whitespacesAndNewlines.union(.punctuationCharacters))
        guard core.unicodeScalars.contains(where: CharacterSet.alphanumerics.contains) else {
            return false
        }
        let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
        var searched = name.startIndex..<name.endIndex
        while let found = name.range(of: core, options: options, range: searched) {
            let before =
                found.lowerBound == name.startIndex
                ? nil : name[name.index(before: found.lowerBound)]
            let after = found.upperBound == name.endIndex ? nil : name[found.upperBound]
            if !isWordCharacter(before), !isWordCharacter(after) { return true }
            searched = name.index(after: found.lowerBound)..<name.endIndex
        }
        return false
    }

    private static func isWordCharacter(_ character: Character?) -> Bool {
        character.map { $0.isLetter || $0.isNumber } ?? false
    }

    /// The key a field's value is found under: its name, or `folder:2` and higher for a
    /// folder further up (ADR 0089).
    static func key(of field: Field, format: FieldFormat?) -> String {
        guard case .level(let level) = format else { return field.valueKey }
        return folderKey(level: level)
    }

    static func write(_ value: Value?, for field: Field, format: FieldFormat?) -> String? {
        switch (value, field.kind) {
        case (.date(let year, let month, let day), .date):
            return (format?.dateTemplate ?? .standard).write(year: year, month: month, day: day)
        case (.text(let code), .documentKind):
            return DocumentKind(rawValue: code).flatMap {
                FieldFormat.word(for: $0, format: format)
            }
        case (.text(let text), .number), (.text(let text), .text), (.text(let text), .fixed),
            (.text(let text), .year), (.text(let text), .sequence):
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return nil }
            switch format {
            case .twoDigitYear: return String(trimmed.suffix(2))
            case .textCase(let textCase): return textCase.apply(to: trimmed)
            default: return trimmed
            }
        default:
            return nil
        }
    }

    static func pattern(
        for part: Part, fixed: [String: String], captured: inout Capture
    )
        -> String
    {
        switch part {
        case .text(let text):
            return captured.loose == nil
                ? NSRegularExpression.escapedPattern(for: text) : loosePattern(for: text, &captured)
        case .optional(let inner):
            return "(?:"
                + inner.map { pattern(for: $0, fixed: fixed, captured: &captured) }.joined()
                + ")?"
        case .choice(let inner):
            captured.tokenKey = fields(in: inner).first?.name
            defer { captured.tokenKey = nil }
            return "(?:"
                + inner.map { pattern(for: $0, fixed: fixed, captured: &captured) }
                .joined(separator: "|") + ")"
        case .alternatives(let all):
            return "(?:"
                + all.map {
                    $0.map { pattern(for: $0, fixed: fixed, captured: &captured) }.joined()
                }
                .joined(separator: "|") + ")"
        case .counter(let series):
            return pattern(for: series, captured: &captured)
        case .field(let field, let format):
            return pattern(for: field, format: format, fixed: fixed, captured: &captured)
        }
    }

    /// A kind of document's words, a number's word with a digit, or any text.
    private static func wordsPattern(
        for field: Field, format: FieldFormat?, textCase: TextCase?, captured: inout Capture
    ) -> String {
        let body: String
        switch field.kind {
        case .documentKind:
            let words = FieldFormat.recognizedWords(format: format).map(
                NSRegularExpression.escapedPattern(for:))
            body = "(?:" + words.joined(separator: "|") + ")"
        case .number: body = textCase?.pattern(text: false) ?? "[^ ]*[0-9][^ ]*"
        default: body = textCase?.pattern(text: true) ?? ".+?"
        }
        return plain(body, field: field.name, captured: &captured)
    }

    /// A year: a series' year, or one from the content, which is a value like any other.
    private static func yearPattern(
        for field: Field, format: FieldFormat?, captured: inout Capture
    ) -> String {
        let digits = format == .twoDigitYear ? "[0-9]{2}" : "[0-9]{4}"
        guard field.source == nil else {
            return plain(digits, field: field.name, captured: &captured)
        }
        return group(yearGroup, digits, field: field.name, captured: &captured)
    }

    private static func pattern(
        for field: Field, format: FieldFormat?, fixed: [String: String],
        captured: inout Capture
    ) -> String {
        var textCase: TextCase?
        if case .textCase(let found) = format { textCase = found }
        switch field.kind {
        case .date:
            return group(
                dateGroup, (format?.dateTemplate ?? .standard).pattern, field: field.name,
                captured: &captured)
        case .year:
            return yearPattern(for: field, format: format, captured: &captured)
        case .sequence: return group(seqGroup, "[0-9]+", field: field.name, captured: &captured)
        case .documentKind, .number, .text:
            return wordsPattern(for: field, format: format, textCase: textCase, captured: &captured)
        case .fixed:
            guard let value = fixed[key(of: field, format: format)] else { return matchNothing }
            if captured.loose != nil { return looseGroup(for: value, &captured) }
            let body = NSRegularExpression.escapedPattern(for: value)
            guard captured.everyField else { return body }
            captured.addGroup(for: field.name)
            return "(" + body + ")"
        }
    }

    /// A named group for the first field of its kind, so a name can be read back.
    /// A field's pattern, in a plain group when every field is captured. Then a field may
    /// also be a gap, as in a proposal it could not fill in.
    private static func plain(_ body: String, field: String, captured: inout Capture) -> String {
        guard captured.everyField else { return body }
        captured.addGroup(for: field)
        return "(" + body + "|" + NSRegularExpression.escapedPattern(for: gap) + ")"
    }

    /// The group of a series. One whose expression fits more numbers than it gives is
    /// noted with a group of its own, by which a match is checked.
    private static func pattern(for series: Series, captured: inout Capture) -> String {
        let field = Field.seq.name
        guard series.fitsMoreThanItGives else {
            return group(seqGroup, series.pattern, field: field, captured: &captured)
        }
        let index = captured.checked.count
        let marker = checkedMarker(index)
        let numbers = marker + series.pattern
        if captured.everyField {
            let body = plain(numbers, field: field, captured: &captured)
            // Each plain group is one field, so this one's number is the count of fields.
            captured.checked.append(
                CheckedSeries(series: series, group: .at(captured.keys.count), marker: marker))
            return body
        }
        let name = checkedGroupPrefix + String(index)
        captured.checked.append(CheckedSeries(series: series, group: .named(name), marker: marker))
        let body = "(?<" + name + ">" + numbers + ")"
        return group(seqGroup, body, field: field, captured: &captured)
    }

    private static func group(
        _ name: String, _ body: String, field: String, captured: inout Capture
    ) -> String {
        if captured.everyField { return plain(body, field: field, captured: &captured) }
        guard captured.named.insert(name).inserted else { return "(?:" + body + ")" }
        return "(?<" + name + ">" + body + ")"
    }
}
