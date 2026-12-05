import Foundation

/// Writing the separator after a field right, where a name leaves it out or writes it
/// otherwise, at the end the module's values show for that field (ADR 0169).
extension NameTemplate {
    /// The fewest letters a start of a value has to show where its field ends: a shorter
    /// start is too often a common word.
    static let shortestFieldStart = 4

    /// The name with the separator after a field written as the template writes it, where
    /// the name's words before it are a value of that field in `values`, or the start of one
    /// in whole words, the longest first. Nil when no such name fits.
    func separatorWrittenRight(
        _ name: String, fixed: [String: String], values: [[String: Value]]
    ) -> String? {
        for variant in variants {
            for (field, separator) in Self.fieldsBeforeASeparator(in: variant.parts) {
                let texts = values.compactMap { set -> String? in
                    guard case .text(let text) = set[field.valueKey] else { return nil }
                    return text
                }
                for start in Self.starts(of: texts) {
                    for written in Self.withSeparator(separator, after: start, in: name)
                    where holds(written, field: field.name, start: start, fixed: fixed) {
                        return written
                    }
                }
            }
        }
        return nil
    }

    /// Whether `name` fits with `field` taking `start`, as the name writes it.
    private func holds(_ name: String, field: String, start: String, fixed: [String: String])
        -> Bool
    {
        guard matches(name, fixed: fixed) else { return false }
        return fieldMarks(in: name, fixed: fixed).contains { mark in
            mark.key == field
                && name[mark.range].compare(
                    start, options: [.caseInsensitive, .diacriticInsensitive])
                    == .orderedSame
        }
    }

    /// The text fields followed by fixed text of spaces and punctuation alone, with that
    /// text. The rest of the name is left out: its value is the old name itself, which shows
    /// no field's end.
    private static func fieldsBeforeASeparator(in parts: [Part]) -> [(Field, String)] {
        zip(parts, parts.dropFirst()).compactMap { part, next in
            guard case .field(let field, _) = part, field.kind == .text,
                field.name != restOfNameField, case .text(let separator) = next,
                !separator.contains(where: isWordCharacter),
                separator.contains(where: { !$0.isWhitespace })
            else { return nil }
            return (field, separator)
        }
    }

    /// Each text and its starts in whole words of at least `shortestFieldStart` letters, the
    /// longest first.
    private static func starts(of texts: [String]) -> [String] {
        var starts: [String] = []
        for text in texts {
            let words = text.split(separator: " ")
            for count in stride(from: words.count, through: 1, by: -1) {
                let start = words.prefix(count).joined(separator: " ")
                let isWhole = count == words.count
                guard isWhole || start.filter(\.isLetter).count >= shortestFieldStart else {
                    continue
                }
                if !starts.contains(start) { starts.append(start) }
            }
        }
        return starts.sorted { $0.count > $1.count }
    }

    /// `name` with `separator` in place of the spaces and punctuation after each place where
    /// it holds `start` as whole words, ignoring case and accents; none where `separator`
    /// is already there.
    private static func withSeparator(_ separator: String, after start: String, in name: String)
        -> [String]
    {
        var written: [String] = []
        var searched = name.startIndex..<name.endIndex
        while let found = name.range(
            of: start, options: [.caseInsensitive, .diacriticInsensitive], range: searched)
        {
            searched = found.upperBound..<name.endIndex
            let startsAWord =
                found.lowerBound == name.startIndex
                || !isWordCharacter(name[name.index(before: found.lowerBound)])
            let gapEnd = name[found.upperBound...].firstIndex(where: isWordCharacter)
            guard startsAWord, let gapEnd, gapEnd > found.upperBound,
                name[found.upperBound..<gapEnd] != separator
            else { continue }
            var result = name
            result.replaceSubrange(found.upperBound..<gapEnd, with: separator)
            written.append(result)
        }
        return written
    }

    /// The first two text fields that stand side by side with nothing but spaces between
    /// them, which no rule can tell apart in a name; nil when there are none (ADR 0170). A
    /// date, a number or a fixed field has a form of its own, so it is never one of them.
    public var fieldsRunTogether: (first: String, second: String)? {
        for variant in variants {
            let parts = variant.parts.filter { part in
                guard case .text(let text) = part else { return true }
                return !text.allSatisfy(\.isWhitespace)
            }
            for (part, next) in zip(parts, parts.dropFirst()) {
                if case .field(let first, _) = part, first.kind == .text,
                    case .field(let second, _) = next, second.kind == .text
                {
                    return (first.name, second.name)
                }
            }
        }
        return nil
    }

    private static func isWordCharacter(_ character: Character) -> Bool {
        character.isLetter || character.isNumber
    }
}
