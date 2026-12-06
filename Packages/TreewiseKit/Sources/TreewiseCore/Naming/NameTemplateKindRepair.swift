import Foundation

/// A kind of document has one right word, the one the pattern writes for it: a name that
/// names the kind otherwise gets it written so, and the user can keep their own word in the
/// pattern instead (ADR 0171).
extension NameTemplate {
    /// The name with each kind of document written as the template writes it, where the
    /// name names that kind otherwise: another word of the kind in any language, the word in
    /// another case, or a typo of it. Nil when the name has no such word, or the written
    /// name would not fit.
    public func kindWrittenRight(_ name: String, fixed: [String: String] = [:]) -> String? {
        for variant in variants {
            let formats = Self.kindFormats(in: variant.parts)
            let marks = Self.kindMarks(in: name, parts: variant.parts, fixed: fixed)
            var written = name
            // From the end, so the ranges before stay where they are.
            for mark in marks.sorted(by: { $0.range.lowerBound > $1.range.lowerBound }) {
                let word = String(name[mark.range])
                guard let kind = DocumentKind(word: word),
                    let format = formats[mark.key],
                    let right = FieldFormat.word(for: kind, format: format), right != word
                else { continue }
                written.replaceSubrange(mark.range, with: right)
            }
            if written != name, matches(written, fixed: fixed) { return written }
        }
        return nil
    }

    /// The word the name names a kind of document with, as it writes it; nil when it names
    /// none where the template has a kind.
    public func kindWord(in name: String, fixed: [String: String] = [:]) -> String? {
        for variant in variants {
            let marks = Self.kindMarks(in: name, parts: variant.parts, fixed: fixed)
            if let mark = marks.first(where: { DocumentKind(word: String(name[$0.range])) != nil })
            {
                return String(name[mark.range])
            }
        }
        return nil
    }

    /// The template with a kind of document that names no language or words of its own
    /// written in `language`, as the folder's names are (ADR 0171).
    public func writingKinds(in language: String) -> NameTemplate {
        NameTemplate(
            text: text,
            parts: Self.mapKinds(parts) { format in format ?? .kindLanguage(language) })
    }

    /// The template's text with `word` as the word for its kind in every kind field, and the
    /// other kinds written as they were, a plain `{kind}` in `language`; nil when the word
    /// names no kind or the template has no kind field.
    public func keeping(kindWord word: String, language: String) -> String? {
        guard let kept = DocumentKind(word: word) else { return nil }
        let names = Set(Self.fields(in: parts).filter { $0.kind == .documentKind }.map(\.name))
        var written = text
        let tokens = Self.fieldTokens(in: text).filter { names.contains($0.key) }
        for token in tokens.reversed() {
            let inner = text[token.range].dropFirst().dropLast()
            let rest = inner.dropFirst(token.key.count)
            guard rest.isEmpty || rest.hasPrefix(":") else { continue }
            let format =
                rest.isEmpty ? nil : FieldFormat(String(rest.dropFirst()), for: .documentKind)
            let words = Self.words(keeping: word, for: kept, format: format, language: language)
            written.replaceSubrange(
                token.range, with: "{\(token.key):\(words.joined(separator: "|"))}")
        }
        return written == text ? nil : written
    }

    private static func words(
        keeping word: String, for kept: DocumentKind, format: FieldFormat?, language: String
    ) -> [String] {
        if case .kindWords(var own) = format {
            if let index = own.firstIndex(where: { DocumentKind(word: $0) == kept }) {
                own[index] = word
            } else {
                own.append(word)
            }
            return own
        }
        var inLanguage = language
        if case .kindLanguage(let found) = format { inLanguage = found }
        return DocumentKind.allCases.map { kind in
            kind == kept ? word : kind.words(in: inLanguage).first ?? kind.rawValue
        }
    }

    /// The parts of a name the kind fields take where any text may stand for a kind, so a
    /// word the template does not take is found too.
    private static func kindMarks(in name: String, parts: [Part], fixed: [String: String])
        -> [FieldMark]
    {
        let kinds = Set(kindFormats(in: parts).keys)
        let loose = mapKindFields(parts) { field, _ in
            .field(Field(name: field.name, kind: .text, source: field.source), format: nil)
        }
        guard let (match, keys) = matchCapturing(name, loose, fixed: fixed, everyField: true)
        else { return [] }
        return keys.enumerated().compactMap { index, key in
            guard kinds.contains(key), let range = Range(match.range(at: index + 1), in: name)
            else { return nil }
            return FieldMark(key: key, range: range)
        }
    }

    /// The format of each kind field, by its name.
    private static func kindFormats(in parts: [Part]) -> [String: FieldFormat?] {
        var formats: [String: FieldFormat?] = [:]
        _ = mapKindFields(parts) { field, format in
            formats[field.name] = format
            return .field(field, format: format)
        }
        return formats
    }

    private static func mapKinds(_ parts: [Part], _ format: (FieldFormat?) -> FieldFormat?)
        -> [Part]
    {
        mapKindFields(parts) { field, found in .field(field, format: format(found)) }
    }

    /// `parts` with each kind field replaced by what `transform` makes of it.
    private static func mapKindFields(
        _ parts: [Part], _ transform: (Field, FieldFormat?) -> Part
    ) -> [Part] {
        parts.map { part in
            switch part {
            case .field(let field, let format) where field.kind == .documentKind:
                transform(field, format)
            case .text, .field, .counter: part
            case .optional(let inner): .optional(mapKindFields(inner, transform))
            case .choice(let inner): .choice(mapKindFields(inner, transform))
            case .alternatives(let all): .alternatives(all.map { mapKindFields($0, transform) })
            }
        }
    }
}
