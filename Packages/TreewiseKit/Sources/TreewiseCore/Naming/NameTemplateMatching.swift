import Foundation

/// Matching a whole name against a template's parts.
extension NameTemplate {
    /// A series whose expression fits more numbers than the series gives, and the group
    /// that holds its number in a match (ADR 0182).
    struct CheckedSeries {
        enum Group {
            case named(String)
            case at(Int)
        }

        let series: Series
        let group: Group
        /// A comment in the expression where the series' numbers start, which marks where
        /// a number is ruled out.
        let marker: String

        /// The digits the match holds for the series when they are a number the series
        /// does not give; a match without a number for it holds none.
        func refused(in match: NSTextCheckingResult, of name: String) -> Substring? {
            let found =
                switch group {
                case .named(let name): match.range(withName: name)
                case .at(let index): match.range(at: index)
                }
            guard let range = Range(found, in: name), let number = Int(name[range]),
                !series.gives(number)
            else { return nil }
            return name[range]
        }
    }

    /// What the names of the groups for such series start with.
    static let checkedGroupPrefix = "step"

    /// The comment that marks where the numbers of the series at `index` start.
    static func checkedMarker(_ index: Int) -> String { "(?#\(checkedGroupPrefix)\(index))" }

    /// The expression a whole name must match, with what a match is checked by.
    private struct Compiled {
        /// The most readings of one name that are tried.
        private static let mostReadingsTried = 4

        let source: String
        let expression: NSRegularExpression
        /// With `everyField`, the field of each of its groups.
        let keys: [String]
        let checked: [CheckedSeries]

        /// The match of `name`, or nil when it does not fit. A reading with a number its
        /// series does not give is no match; that number is ruled out there and the name
        /// read again, as it may fit another way, such as without an optional part.
        func firstMatch(in name: String) -> NSTextCheckingResult? {
            var source = source
            var expression = expression
            for _ in 0..<Self.mostReadingsTried {
                let whole = NSRange(name.startIndex..., in: name)
                guard let match = expression.firstMatch(in: name, range: whole) else { return nil }
                let refusals = checked.lazy.compactMap { series in
                    series.refused(in: match, of: name).map { (series.marker, $0) }
                }
                guard let (marker, digits) = refusals.first else { return match }
                source = source.replacingOccurrences(
                    of: marker, with: marker + "(?!" + digits + "(?![0-9]))")
                guard let next = try? NSRegularExpression(pattern: source) else { return nil }
                expression = next
            }
            return nil
        }
    }

    /// The match of a whole name against parts without a choice of parts, with a group for
    /// the first date, year and sequence.
    static func match(_ name: String, _ parts: [Part], fixed: [String: String])
        -> NSTextCheckingResult?
    {
        matcher(for: parts, fixed: fixed)(name)
    }

    /// Matches names against parts without a choice of parts, as `match` does. The
    /// expression is compiled once, so matching many names, such as every name in a folder,
    /// costs one compilation.
    static func matcher(for parts: [Part], fixed: [String: String])
        -> (String) -> NSTextCheckingResult?
    {
        guard let compiled = compiled(for: parts, fixed: fixed, everyField: false)
        else { return { _ in nil } }
        return { name in compiled.firstMatch(in: name) }
    }

    /// The match, and with `everyField` the field of each of its groups.
    static func matchCapturing(
        _ name: String, _ parts: [Part], fixed: [String: String], everyField: Bool
    ) -> (match: NSTextCheckingResult, keys: [String])? {
        guard let compiled = compiled(for: parts, fixed: fixed, everyField: everyField),
            let match = compiled.firstMatch(in: name)
        else { return nil }
        return (match, compiled.keys)
    }

    private static func compiled(
        for parts: [Part], fixed: [String: String], everyField: Bool
    ) -> Compiled? {
        var captured = Capture(everyField: everyField)
        let body = parts.map { pattern(for: $0, fixed: fixed, captured: &captured) }.joined()
        let source = "^" + body + "$"
        guard let expression = try? NSRegularExpression(pattern: source) else { return nil }
        return Compiled(
            source: source, expression: expression, keys: captured.keys, checked: captured.checked)
    }
}
