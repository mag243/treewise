import Foundation

/// The months, quarters and halves among the folders below one the user pointed at, so that
/// `2025/03` and `2026/04` are one folder to filing, as `2025` and `2026` are (ADR 0190).
///
/// A folder is of a month only where its siblings, of every year taken together, make a run
/// written alike: at least three different months or two different quarters, gaps allowed,
/// with no sibling written alike numbered beyond them; or both halves. A run is written as a
/// folder template writes it, as `{month:MM MMMM@nl}`, `Q{quarter}` or `H{half}`.
public struct SmartFilingPeriods: Sendable {
    /// A folder's path with its year and its month, quarter or half as marks.
    public struct Place: Hashable, Sendable {
        /// The folders, marked.
        public let folders: [String]
        /// The year, nil for a path of no year.
        public let year: Int?
        /// The month, quarter or half, nil for a path of none.
        public let period: SmartFilingPeriod?
    }

    /// The least different months, quarters and halves that make a run.
    private static let leastRun: [FolderRepeat: Int] = [.month: 3, .quarter: 2, .half: 2]
    /// The highest number looked for beside a run, to tell numbered folders from months.
    private static let highestNumber = 99

    /// Per folder, by its path with the years marked, the folders in it that are of a run:
    /// each with its name marked and its month, quarter or half.
    private let marks: [[String]: [String: (name: String, period: SmartFilingPeriod)]]

    /// The runs among the folders at `paths`, each a path below the folder pointed at.
    public init(_ paths: some Sequence<[String]>) {
        var siblings: [[String]: Set<String>] = [:]
        for path in paths {
            let marked = SmartFilingYear.place(of: path).folders
            for index in marked.indices {
                siblings[Array(marked[..<index]), default: []].insert(marked[index])
            }
        }
        marks = siblings.mapValues(Self.runs(among:))
    }

    /// The path with its year and the runs in it marked.
    public func place(of folders: [String]) -> Place {
        let year = SmartFilingYear.place(of: folders)
        var marked = year.folders
        var period: SmartFilingPeriod?
        for index in marked.indices {
            guard let found = marks[Array(year.folders[..<index])]?[year.folders[index]] else {
                continue
            }
            marked[index] = found.name
            period = period ?? found.period
        }
        return Place(folders: marked, year: year.year, period: period)
    }

    /// The folders with `year` and `month` in place of their marks; a mark without a value
    /// stays.
    public static func folders(_ marked: [String], in year: Int?, month: Int?) -> [String] {
        SmartFilingYear.folders(marked, in: year).map { folder in
            let capital = folder.contains(capitalMonth)
            guard let month,
                let read = try? FolderNameFields(folder.replacing(capitalMonth, with: monthMark)),
                let repeating = read.repeats.first
            else { return folder }
            let occurrence = SmartFilingPeriod(repeating: repeating, month: month).occurrence
            let filled = read.filled(with: FolderTemplateValues(year: year), occurrence: occurrence)
            return capital ? capitalizingMonth(in: filled, occurrence: occurrence) : filled
        }
    }

    /// Whether a folder's name holds a year's mark or a month's, a quarter's or a half's.
    public static func isMarked(_ folder: String) -> Bool {
        SmartFilingYear.isMarked(folder) || isPeriodMarked(folder)
    }

    /// Whether a folder's name holds a month's, a quarter's or a half's mark.
    public static func isPeriodMarked(_ folder: String) -> Bool {
        (try? FolderNameFields(folder.replacing(capitalMonth, with: monthMark)))?.repeats
            .isEmpty == false
    }

    /// The folder's name as the user reads it: a month's mark as `{month}`, whatever its
    /// format.
    public static func shown(_ folder: String) -> String {
        folder.replacingOccurrences(
            of: #"\{[Mm]onth:[^{}]*\}"#, with: "{month}", options: .regularExpression)
    }

    /// How a month's mark starts.
    private static let monthMark = "{month:"
    /// How a month's mark starts whose name the user writes with a capital, as `03 Maart`,
    /// where a template writes `03 maart`.
    private static let capitalMonth = "{Month:"

    /// `filled` with the first month's name in it that is written in lower case, in any
    /// language, long or short, starting with a capital.
    private static func capitalizingMonth(in filled: String, occurrence: Int) -> String {
        let names = MonthNames.Language.allCases.flatMap { language in
            ["MMMM", "MMM"].compactMap {
                FolderTree.name(
                    "{month:\($0)@\(language.rawValue)}", repeatedAs: occurrence,
                    values: FolderTemplateValues())
            }
        }
        for name in names where name.first?.isLowercase == true {
            guard let range = RepeatRecognizer.standingAlone(name, in: filled) else { continue }
            return filled.replacingCharacters(
                in: range, with: name.prefix(1).uppercased() + name.dropFirst())
        }
        return filled
    }

    /// The folders among `names` that are of a run, the longest run first.
    private static func runs(among names: Set<String>) -> [String: (
        name: String, period: SmartFilingPeriod
    )] {
        var rest = names
        var found: [String: (name: String, period: SmartFilingPeriod)] = [:]
        while let run = longestRun(among: rest, siblings: names) {
            for (name, occurrence) in run.members {
                found[name] = (
                    run.name, SmartFilingPeriod(repeating: run.repeating, occurrence: occurrence)
                )
                rest.remove(name)
            }
        }
        return found
    }

    /// Folders whose names differ only in one month, quarter or half.
    private struct Run {
        let name: String
        let field: String
        let repeating: FolderRepeat
        var members: [String: Int] = [:]
        var count: Int { Set(members.values).count }
    }

    private static func longestRun(among names: Set<String>, siblings: Set<String>) -> Run? {
        var best: Run?
        for candidate in RepeatRecognizer.candidates {
            for run in runs(of: candidate, among: names) where isRun(run, among: siblings) {
                if run.count > (best?.count ?? 0) { best = run }
            }
        }
        return best
    }

    /// The groups of `names` that are `candidate` written as one occurrence each, with the
    /// same text around it.
    private static func runs(of candidate: (field: String, count: Int), among names: Set<String>)
        -> [Run]
    {
        let repeating: FolderRepeat =
            FolderRepeat.allCases.first { $0.count == candidate.count } ?? .month
        var runs: [String: Run] = [:]
        for name in names.sorted() {
            for occurrence in 1...candidate.count {
                guard
                    let written = FolderTree.name(
                        candidate.field, repeatedAs: occurrence, values: FolderTemplateValues()),
                    let range = RepeatRecognizer.standingAlone(
                        written, in: name, options: .caseInsensitive)
                else { continue }
                let capital =
                    name[range].first(where: \.isLetter)?.isUppercase == true
                    && written.first(where: \.isLetter)?.isLowercase == true
                let field =
                    capital
                    ? candidate.field.replacing(monthMark, with: capitalMonth) : candidate.field
                let marked =
                    String(name[..<range.lowerBound]) + field + String(name[range.upperBound...])
                runs[
                    marked, default: Run(name: marked, field: candidate.field, repeating: repeating)
                ]
                .members[name] = occurrence
                break
            }
        }
        return Array(runs.values)
    }

    /// Whether a run is long enough and no sibling written alike has a number beyond it.
    private static func isRun(_ run: Run, among siblings: Set<String>) -> Bool {
        guard run.count >= leastRun[run.repeating, default: run.repeating.count] else {
            return false
        }
        guard
            run.field == RepeatRecognizer.monthNumber
                || RepeatRecognizer.markedRepeats.contains(run.field)
        else { return true }
        return !((run.repeating.count + 1)...highestNumber).contains { number in
            FolderTree.name(run.name, repeatedAs: number, values: FolderTemplateValues())
                .map(siblings.contains) ?? false
        }
    }
}
