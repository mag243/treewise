import Foundation
import TreewiseCore

/// One piece of a name, as `PatternRecognizer` reads it (ADR 0067, ADR 0159).
enum NameToken: Hashable {
    /// A whole date, with the format a template writes it in.
    case date(format: String, text: String)
    /// The folder's name.
    case folder
    /// A run of digits.
    case number(String)
    /// Words separated by single spaces, read as one stretch of text.
    case text(String)
    /// What separates the pieces: dashes, dots, underscores, spaces around them.
    case separator(String)

    /// What a name's shape holds of the token: its kind, and the text of a separator.
    var shape: String {
        switch self {
        // Full and short month names share a shape; the group decides which it writes.
        case .date(let format, _): "D:" + format.replacingOccurrences(of: "MMMM", with: "MMM")
        case .folder: "F"
        case .number: "N"
        case .text: "T"
        case .separator(let text): "S:\(text)"
        }
    }

    var text: String {
        switch self {
        case .date(_, let text), .number(let text), .text(let text), .separator(let text): text
        case .folder: ""
        }
    }
}

/// Cuts a name into tokens.
enum NameTokenizer {
    /// A date form a name may hold: its template format, its expression, and where the year,
    /// month and day are among the expression's groups.
    private struct DateForm {
        let format: String
        let expression: NSRegularExpression
        let order: [Int]

        init(_ format: String, _ pattern: String, _ order: [Int]) {
            self.format = format
            // swiftlint:disable:next force_try - fixed text; a bad pattern is a programmer error
            expression = try! NSRegularExpression(pattern: "^" + pattern)
            self.order = order
        }
    }

    /// The dates read anywhere in a name, the clearest first, compiled once, as every
    /// position of every name is tried against them.
    private static let dateExpressions: [DateForm] = [
        DateForm("yyyy.MM.dd", #"(\d{4})\.(\d{2})\.(\d{2})"#, [1, 2, 3]),
        DateForm("yyyy-MM-dd", #"(\d{4})-(\d{2})-(\d{2})"#, [1, 2, 3]),
        DateForm("dd.MM.yyyy", #"(\d{2})\.(\d{2})\.(\d{4})"#, [3, 2, 1]),
        DateForm("dd-MM-yyyy", #"(\d{2})-(\d{2})-(\d{4})"#, [3, 2, 1]),
        DateForm("yyyyMMdd", #"(\d{4})(\d{2})(\d{2})"#, [1, 2, 3]),
    ]
    /// The days of a month a date may name.
    private static let days = 1...31

    /// The tokens of a name without its extension; the folder's name, where it stands
    /// whole, is one token.
    static func tokens(of stem: String, folderName: String) -> [NameToken] {
        var tokens: [NameToken] = []
        var rest = Substring(stem)
        while !rest.isEmpty {
            if !folderName.isEmpty, rest.hasPrefix(folderName),
                isBoundary(rest.dropFirst(folderName.count).first)
            {
                tokens.append(.folder)
                rest = rest.dropFirst(folderName.count)
            } else if let (format, length) = date(at: rest) ?? monthNameDate(at: rest) {
                tokens.append(.date(format: format, text: String(rest.prefix(length))))
                rest = rest.dropFirst(length)
            } else if let first = rest.first, first.isNumber {
                let digits = rest.prefix { $0.isNumber }
                // One too long to count, such as a video's identity, is text.
                let counts = digits.count <= NameTemplate.mostSeriesDigits
                tokens.append(counts ? .number(String(digits)) : .text(String(digits)))
                rest = rest.dropFirst(digits.count)
            } else if let first = rest.first, first.isLetter {
                let words = textRun(at: rest)
                tokens.append(.text(String(words)))
                rest = rest.dropFirst(words.count)
            } else {
                let separator = rest.prefix { !$0.isLetter && !$0.isNumber }
                tokens.append(.separator(String(separator)))
                rest = rest.dropFirst(separator.count)
            }
        }
        return tokens
    }

    /// Words of letters joined by single spaces. Digits right after letters are a number of
    /// their own, so `Q3` reads as `Q` and `3`.
    private static func textRun(at rest: Substring) -> Substring {
        var end = rest.startIndex
        while true {
            let word = rest[end...].prefix { $0.isLetter }
            guard !word.isEmpty else { break }
            end = rest.index(end, offsetBy: word.count)
            let after = rest[end...]
            guard after.first == " ", let next = after.dropFirst().first, next.isLetter,
                monthNameDate(at: after.dropFirst()) == nil
            else { break }
            end = rest.index(after: end)
        }
        return rest[..<end]
    }

    /// The most digits of a day before a month's name.
    private static let dayDigits = 2
    /// The digits of a year a name writes in full, as after a month's name.
    static let yearDigits = 4

    /// A date with a month's name, in English, Dutch or German: `14 March 2026`,
    /// `03 mrt 2026` or `maart 2026`, with its format; the language is the group's to tell.
    static func monthNameDate(at rest: Substring) -> (String, Int)? {
        var text = rest
        let day = text.prefix(dayDigits).prefix(while: \.isNumber)
        var format = ""
        if !day.isEmpty {
            guard let dayNumber = Int(day), days.contains(dayNumber),
                text.dropFirst(day.count).first == " "
            else { return nil }
            format = day.count == dayDigits && day.first == "0" ? "dd " : "d "
            text = text.dropFirst(day.count + 1)
        }
        guard let month = MonthNames.month(atStartOf: text),
            text.dropFirst(month.length).first == " "
        else { return nil }
        let word = String(text.prefix(month.length))
        format += isShortName(word) ? "MMM " : "MMMM "
        text = text.dropFirst(month.length + 1)
        let year = text.prefix(while: \.isNumber)
        guard year.count == yearDigits, isBoundary(text.dropFirst(year.count).first) else {
            return nil
        }
        format += "yyyy"
        return (
            format, rest.distance(from: rest.startIndex, to: text.dropFirst(year.count).startIndex)
        )
    }

    /// Whether a month's name is only ever a short one, as `Mar`; `May` is a full name too.
    private static func isShortName(_ word: String) -> Bool {
        PatternRecognizer.months.allSatisfy { month in
            MonthNames.Language.allCases.allSatisfy {
                MonthNames.name(of: month, short: false, in: $0).lowercased() != word.lowercased()
            }
        }
    }

    /// The date a token's text holds, its first day for a month without a day.
    static func value(ofDate text: String) -> NameTemplate.Value? {
        let whole = NSRange(text.startIndex..., in: text)
        for form in dateExpressions {
            guard let match = form.expression.firstMatch(in: text, range: whole),
                match.range == whole
            else { continue }
            let parts = form.order.compactMap { group in
                Range(match.range(at: group), in: text).flatMap { Int(text[$0]) }
            }
            return parts.count == 3 ? .date(year: parts[0], month: parts[1], day: parts[2]) : nil
        }
        let words = text.split(separator: " ")
        guard let year = words.last.flatMap({ Int($0) }),
            let month = words.lazy.compactMap({ MonthNames.month(atStartOf: $0)?.month }).first
        else { return nil }
        return .date(year: year, month: month, day: words.first.flatMap { Int($0) } ?? 1)
    }

    private static func isBoundary(_ character: Character?) -> Bool {
        guard let character else { return true }
        return !(character.isLetter || character.isNumber)
    }

    private static func date(at rest: Substring) -> (String, Int)? {
        let text = String(rest)
        for candidate in dateExpressions {
            guard
                let match = candidate.expression.firstMatch(
                    in: text, range: NSRange(text.startIndex..., in: text)),
                let range = Range(match.range, in: text),
                isBoundary(text[range.upperBound...].first)
            else { continue }
            let parts = candidate.order.compactMap { group in
                Range(match.range(at: group), in: text).flatMap { Int(text[$0]) }
            }
            guard parts.count == 3, PatternRecognizer.months.contains(parts[1]),
                days.contains(parts[2])
            else {
                continue
            }
            return (candidate.format, text.distance(from: text.startIndex, to: range.upperBound))
        }
        return nil
    }
}
