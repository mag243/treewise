import Foundation

/// Recognizes repeating folders in a template's tree (ADR 0100, ADR 0160): sibling folders whose names
/// differ only in a month, a quarter or a half become one folder with `{month}`, `{quarter}`
/// or `{half}`, holding the folders of them all. A run counts from the first, without a gap,
/// of at least `leastRun`, or both halves; nothing below a repeating folder repeats again.
/// Each folder keeps its name settings (ADR 0101); a repeating folder takes those of the
/// first of its run that has any.
enum RepeatRecognizer {
    /// The fewest months or quarters in a run, as ADR 0067 asks 3 names for a pattern.
    static let leastRun = 3
    /// The month formats tried, the most written first.
    private static let monthFormats = [
        "MM MMMM", "MM - MMMM", "MM-MMMM", "MM_MMMM", "MM. MMMM", "MM MMM", "MMMM", "MMM",
    ]
    /// A month written only as its number, which needs no language.
    static let monthNumber = "{month:MM}"
    /// The other repeats, after their letter as ADR 0067 reads a quarter and a half.
    static let markedRepeats = ["Q{quarter}", "H{half}"]

    /// Every repeat a name is compared with.
    static let candidates: [(field: String, count: Int)] = {
        var fields = monthFormats.flatMap { format in
            MonthNames.Language.allCases.map { "{month:\(format)@\($0.rawValue)}" }
        }
        fields.append(monthNumber)
        return fields.map { ($0, FolderRepeat.month.count) }
            + [
                (markedRepeats[0], FolderRepeat.quarter.count),
                (markedRepeats[1], FolderRepeat.half.count),
            ]
    }()

    /// `tree` with the repeats among the folders of each folder recognized, its root kept.
    static func recognizing(in tree: FolderTree) -> FolderTree {
        FolderTree(name: tree.name, folders: recognizing(among: tree.folders), names: tree.names)
    }

    private static func recognizing(among folders: [FolderTree]) -> [FolderTree] {
        var rest = folders
        var repeating: [FolderTree] = []
        while let run = bestRun(among: rest) {
            rest.removeAll { run.folders.contains($0) }
            repeating.append(
                FolderTree(
                    name: run.name, folders: merged(run.folders.flatMap(\.folders)),
                    names: run.firstNames))
        }
        return repeating + rest.map(recognizing(in:))
    }

    /// A group of folders that differ only in one repeat.
    private struct Run {
        let name: String
        var occurrences: [Int: FolderTree] = [:]
        /// The folders of the run, the first month, quarter or half first.
        var folders: [FolderTree] { occurrences.sorted { $0.key < $1.key }.map(\.value) }
        /// The name settings of the first folder of the run that has any.
        var firstNames: FolderNameSettings? { folders.lazy.compactMap(\.names).first }
    }

    /// The longest run among `folders`, the most written format first on a tie.
    private static func bestRun(among folders: [FolderTree]) -> Run? {
        var best: Run?
        for candidate in candidates {
            for run in runs(of: candidate, among: folders)
            where isComplete(run, of: candidate.count) {
                if run.occurrences.count > (best?.occurrences.count ?? 0) { best = run }
            }
        }
        return best
    }

    /// The groups of folders whose names are `field` written as one occurrence each, with
    /// the same text around it.
    private static func runs(of candidate: (field: String, count: Int), among folders: [FolderTree])
        -> [Run]
    {
        let field = candidate.field
        let values = FolderTemplateValues()
        var runs: [String: Run] = [:]
        for folder in folders {
            for occurrence in 1...candidate.count {
                guard let written = FolderTree.name(field, repeatedAs: occurrence, values: values),
                    let range = standingAlone(written, in: folder.name)
                else { continue }
                let name =
                    String(folder.name[..<range.lowerBound]) + field
                    + String(folder.name[range.upperBound...])
                if runs[name, default: Run(name: name)].occurrences[occurrence] == nil {
                    runs[name, default: Run(name: name)].occurrences[occurrence] = folder
                }
            }
        }
        return Array(runs.values)
    }

    /// Where `written` stands in `name`, not as part of a longer number.
    static func standingAlone(
        _ written: String, in name: String, options: String.CompareOptions = []
    ) -> Range<String.Index>? {
        guard let range = name.range(of: written, options: options) else { return nil }
        let before =
            range.lowerBound == name.startIndex ? nil : name[name.index(before: range.lowerBound)]
        let after = range.upperBound == name.endIndex ? nil : name[range.upperBound]
        guard before?.isNumber != true, after?.isNumber != true else { return nil }
        return range
    }

    /// Whether a run counts from the first without a gap, long enough, or holds both halves.
    private static func isComplete(_ run: Run, of count: Int) -> Bool {
        let found = Set(run.occurrences.keys)
        guard found == Set(1...found.count), found.count <= count else { return false }
        return found.count >= min(leastRun, count)
    }

    /// Folders of the same name taken together, with the folders of each.
    static func merged(_ folders: [FolderTree]) -> [FolderTree] {
        var byName: [String: [FolderTree]] = [:]
        for folder in folders { byName[folder.name, default: []].append(folder) }
        return byName.map { name, same in
            FolderTree(
                name: name, folders: merged(same.flatMap(\.folders)),
                names: same.lazy.compactMap(\.names).first)
        }
    }
}
