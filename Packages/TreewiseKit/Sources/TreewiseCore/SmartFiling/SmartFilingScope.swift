import Foundation

/// Which folders below one the user pointed at are read (ADR 0186): those not left out, and
/// of those of a year the last years, counted from the newest that is not left out. A folder
/// is left out by its path with its year and its month, quarter or half marked (ADR 0190).
public struct SmartFilingScope: Sendable {
    private let source: SmartFilingSource
    private let periods: SmartFilingPeriods
    private let newestYear: Int?

    /// The scope of `source` in a tree that has `folders`, each by its path below the folder
    /// pointed at.
    public init(_ source: SmartFilingSource, folders: some Sequence<[String]>) {
        let folders = Array(folders)
        self.source = source
        let periods = SmartFilingPeriods(folders)
        self.periods = periods
        newestYear =
            folders.map(periods.place).filter { !Self.leaves(out: $0.folders, in: source) }
            .compactMap(\.year).max()
    }

    /// The folder's path with its year and its month, quarter or half marked.
    public func marked(_ folder: [String]) -> [String] {
        periods.place(of: folder).folders
    }

    /// The years read, nil where no folder has a year or all are read.
    public var years: ClosedRange<Int>? {
        guard let newestYear, let years = source.years, years > 0 else { return nil }
        return (newestYear - years + 1)...newestYear
    }

    /// Whether the files directly in the folder at this path are read.
    public func reads(_ folder: [String]) -> Bool {
        let place = periods.place(of: folder)
        guard !Self.leaves(out: place.folders, in: source) else { return false }
        guard let year = place.year, let years = source.years, let newestYear else { return true }
        return year > newestYear - years
    }

    /// Whether the user left a folder out, by itself or with one it is in, whatever its year.
    public static func leaves(out marked: [String], in source: SmartFilingSource) -> Bool {
        for end in marked.indices {
            if source.leftOut.contains(Array(marked[...end])) { return true }
            if source.leftOutNames.contains(where: { fits(marked[end], $0) }) { return true }
        }
        return false
    }

    /// Whether a folder's name fits a pattern, in which `*` stands for any characters.
    private static func fits(_ name: String, _ pattern: String) -> Bool {
        let trimmed = pattern.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return false }
        let expression = trimmed.split(separator: "*", omittingEmptySubsequences: false)
            .map { NSRegularExpression.escapedPattern(for: String($0)) }.joined(separator: ".*")
        return name.range(
            of: "^\(expression)$",
            options: [.regularExpression, .caseInsensitive, .diacriticInsensitive]) != nil
    }
}
