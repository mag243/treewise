import Foundation

/// The year in the folders of a path as a mark, so that `2025/Salary` and `2026/Salary` are
/// one folder to filing (ADR 0185). A year counts inside a name too, as in `Tax 2024`, which
/// `YearFolders` does not take for a year's folder: filing looks for the same folder in
/// another year, however it is named.
public enum FilingYear {
    /// What stands for the year in a folder's name.
    public static let mark = "{year}"

    /// A year from 1950 to 2099 that no digit stands against.
    private static let pattern = #"(?<![0-9])(19[5-9][0-9]|20[0-9]{2})(?![0-9])"#

    /// The folders with each year as the mark, and the first year in them; nil for none.
    public static func place(of folders: [String]) -> (folders: [String], year: Int?) {
        var year: Int?
        let marked = folders.map { folder -> String in
            if year == nil, let found = folder.range(of: pattern, options: .regularExpression) {
                year = Int(folder[found])
            }
            return folder.replacingOccurrences(
                of: pattern, with: mark, options: .regularExpression)
        }
        return (marked, year)
    }

    /// The folders with `year` in place of the mark; as they are without a year.
    public static func folders(_ marked: [String], in year: Int?) -> [String] {
        guard let year else { return marked }
        return marked.map { $0.replacing(mark, with: String(year)) }
    }
}
