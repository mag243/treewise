import Foundation

/// Which part of a name each field filled in, and where the fields sit in a template's
/// text, so the two can share a colour per field.
extension NameTemplate {
    /// A part of a name that a field filled in, or a field in a template's text.
    public struct FieldMark: Hashable, Sendable {
        /// The field: the first of a choice of fields, so a choice is one field; for a
        /// `{year}` the period it belongs to, so the two are one (ADR 0207).
        public let key: String
        /// Where it sits.
        public let range: Range<String.Index>
    }

    /// The parts of a name without its extension that fields filled in, in the first part
    /// of a choice of parts that it fits. Fixed text is not marked, and a name that does
    /// not fit gives none.
    public func fieldMarks(in name: String, fixed: [String: String] = [:]) -> [FieldMark] {
        for variant in variants {
            guard
                let (match, keys) = Self.matchCapturing(
                    name, variant.parts, fixed: fixed, everyField: true)
            else { continue }
            let period = Self.periodOfTheYear(in: variant.parts)
            return keys.enumerated().compactMap { index, key in
                let owner = key == Field.year.name ? period ?? key : key
                return Range(match.range(at: index + 1), in: name).map {
                    FieldMark(key: owner, range: $0)
                }
            }
        }
        return []
    }

    /// The name of the period a `{year}` belongs to in these parts; nil without one, or
    /// where a year is the document's.
    private static func periodOfTheYear(in parts: [Part]) -> String? {
        let fields = fields(in: parts)
        guard !fields.contains(where: { $0.kind == .year && $0.source != nil }) else { return nil }
        return fields.first { $0.kind == .period }?.name
    }

    /// The fields in a template's text, as they are written, so text
    /// being typed can show them too; an unfinished field is none yet.
    public static func fieldTokens(in text: String) -> [FieldMark] {
        let tokens = writtenTokens(in: text)
        let year = "{\(Field.year.name)"
        let periods = tokens.filter { token in
            let written = text[token.range]
            return CalendarPeriod.Unit(rawValue: token.key) != nil
                && !written.hasPrefix("{\(token.key):\(Field.Source.content.rawValue)")
        }
        guard !periods.isEmpty else { return tokens }
        return tokens.map { token in
            let written = text[token.range]
            guard token.key == Field.year.name,
                !written.hasPrefix(year + ":" + Field.Source.content.rawValue)
            else { return token }
            let part = partOfAChoice(at: token.range.lowerBound, in: text)
            let places = periods.map { partOfAChoice(at: $0.range.lowerBound, in: text) }
            // The period in the same part of a choice, else one outside it, which stands in
            // every name; a year outside a choice goes with the first period.
            let owner =
                places.firstIndex(of: part)
                ?? (part == nil ? 0 : places.firstIndex { $0 == nil })
            return FieldMark(key: owner.map { periods[$0].key } ?? token.key, range: token.range)
        }
    }

    /// Which part of a choice of parts a place in a template's text is in, counted through
    /// the whole text; nil outside a choice.
    private static func partOfAChoice(at place: String.Index, in text: String) -> Int? {
        var part = 0
        var isInChoice = false
        var isInField = false
        for character in text[..<place] {
            switch character {
            case "{": isInField = true
            case "}": isInField = false
            case "<": (isInChoice, part) = (true, part + 1)
            case ">": isInChoice = false
            case "|" where isInChoice && !isInField: part += 1
            default: break
            }
        }
        return isInChoice ? part : nil
    }

    private static func writtenTokens(in text: String) -> [FieldMark] {
        var tokens: [FieldMark] = []
        var rest = text[...]
        while let open = rest.firstIndex(of: "{"),
            let close = rest[open...].firstIndex(of: "}")
        {
            let inner = text[text.index(after: open)..<close]
            let key = String(inner.prefix { $0 != "|" && $0 != ":" })
            if !key.isEmpty {
                tokens.append(FieldMark(key: key, range: open..<text.index(after: close)))
            }
            rest = text[text.index(after: close)...]
        }
        return tokens
    }

    /// The fields of a template's text in the order they first appear, which gives each
    /// its colour.
    public static func fieldOrder(in text: String) -> [String] {
        var seen: Set<String> = []
        return fieldTokens(in: text).map(\.key).filter { seen.insert($0).inserted }
    }

    /// What is wrong with a pattern's form, whatever module fills it in, or nil: every
    /// field it names counts as known, `{date}` as a date and the rest as text.
    public static func problemInForm(of text: String) -> Problem? {
        let supplied = Set(Field.suppliedByTreewise.map(\.name))
        let named = Set(text.matches(of: /\{([^{}:|]+)/).map { String($0.1) })
            .union(text.matches(of: /\|([^{}:|<>]+)[|}]/).map { String($0.1) })
            .subtracting(supplied)
        let fields = named.map { Field(name: $0, kind: $0 == "date" ? .date : .text) }
        if case .failure(let problem) = parse(text, fields: fields + Field.suppliedByTreewise) {
            return problem
        }
        return nil
    }
}
