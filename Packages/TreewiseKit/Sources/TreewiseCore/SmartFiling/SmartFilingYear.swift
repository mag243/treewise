import Foundation

/// The year in the folders of a path as a mark, so that `2025/Salary` and `2026/Salary` are
/// one folder to filing (ADR 0185, ADR 0190). A year counts inside a name too, as in
/// `Tax 2024`, which `YearFolders` does not take for a year's folder: filing looks for the same
/// folder in another year, however it is named.
///
/// The year is that of the first folder that is a year alone, else the first year in a name.
/// A year in a folder above that one stays as it is written, as `Since 2019`; one in that
/// folder or below is written as its distance from the year, as `{year}-{year+1}`.
public enum SmartFilingYear {
    /// What stands for the year in a folder's name.
    public static let mark = "{year}"

    /// A year from 1950 to 2099 that no digit stands against.
    private static let pattern = #"(?<![0-9])(19[5-9][0-9]|20[0-9]{2})(?![0-9])"#
    /// A year's mark, with its distance from the year after a sign.
    private static let markPattern = #"\{year(?:([+-])([0-9]+))?\}"#

    /// The folders with each year from the year's folder down as a mark, and the year; nil
    /// for none.
    public static func place(of folders: [String]) -> (folders: [String], year: Int?) {
        let whole = folders.firstIndex {
            $0.range(of: "^\(pattern)$", options: .regularExpression) != nil
        }
        guard
            let index = whole
                ?? folders.firstIndex(where: {
                    $0.range(of: pattern, options: .regularExpression) != nil
                }),
            let found = folders[index].range(of: pattern, options: .regularExpression),
            let year = Int(folders[index][found])
        else { return (folders, nil) }
        let marked = folders.enumerated().map { position, folder in
            position < index ? folder : marking(folder, from: year)
        }
        return (marked, year)
    }

    /// The folders with `year` in place of each mark, at its distance; as they are without a
    /// year.
    public static func folders(_ marked: [String], in year: Int?) -> [String] {
        guard let year else { return marked }
        return marked.map { folder in
            replacing(markPattern, in: folder) { match, text in
                let sign = Range(match.range(at: 1), in: text).map { String(text[$0]) }
                let distance = Range(match.range(at: 2), in: text).flatMap { Int(text[$0]) } ?? 0
                return String(sign == "-" ? year - distance : year + distance)
            }
        }
    }

    /// Whether a folder's name holds a year's mark.
    public static func isMarked(_ folder: String) -> Bool {
        folder.range(of: markPattern, options: .regularExpression) != nil
    }

    /// The name with each year's mark as a space, for its words.
    public static func withoutMarks(_ folder: String) -> String {
        folder.replacingOccurrences(of: markPattern, with: " ", options: .regularExpression)
    }

    /// The folder with each year in it as its distance from `year`.
    private static func marking(_ folder: String, from year: Int) -> String {
        replacing(pattern, in: folder) { match, text in
            guard let range = Range(match.range, in: text), let found = Int(text[range]) else {
                return ""
            }
            let distance = found - year
            return distance == 0 ? mark : "{year\(distance > 0 ? "+" : "-")\(abs(distance))}"
        }
    }

    /// `text` with each match of `pattern` written by `write`.
    private static func replacing(
        _ pattern: String, in text: String,
        _ write: (NSTextCheckingResult, String) -> String
    ) -> String {
        // swiftlint:disable:next force_try - the two fixed expressions above, tested by every call
        let expression = try! NSRegularExpression(pattern: pattern)
        var result = ""
        var rest = text.startIndex
        for match in expression.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            guard let range = Range(match.range, in: text) else { continue }
            result += text[rest..<range.lowerBound] + write(match, text)
            rest = range.upperBound
        }
        return result + text[rest...]
    }
}
