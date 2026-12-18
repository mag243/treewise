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

        /// Whether the number the match holds for the series is one the series gives; a
        /// match without a number for it says nothing against it.
        func holds(for match: NSTextCheckingResult, in name: String) -> Bool {
            let found =
                switch group {
                case .named(let name): match.range(withName: name)
                case .at(let index): match.range(at: index)
                }
            guard let range = Range(found, in: name), let number = Int(name[range]) else {
                return true
            }
            return series.gives(number)
        }
    }

    /// What the names of the groups for such series start with.
    static let checkedGroupPrefix = "step"

    /// The expression a whole name must match, with what a match is checked by.
    private struct Compiled {
        let expression: NSRegularExpression
        /// With `everyField`, the field of each of its groups.
        let keys: [String]
        let checked: [CheckedSeries]

        /// The match of `name`, or nil when it does not fit or holds a number its series
        /// does not give.
        func firstMatch(in name: String) -> NSTextCheckingResult? {
            let whole = NSRange(name.startIndex..., in: name)
            guard let match = expression.firstMatch(in: name, range: whole),
                checked.allSatisfy({ $0.holds(for: match, in: name) })
            else { return nil }
            return match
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
        guard let expression = try? NSRegularExpression(pattern: "^" + body + "$") else {
            return nil
        }
        return Compiled(expression: expression, keys: captured.keys, checked: captured.checked)
    }
}
