import Foundation
import TreewiseCore
import TreewiseModuleInterface

/// What Treewise says of a folder it learns from: the line in Settings and the report after
/// reading it (ADR 0186, ADR 0187).
public enum SmartFilingReportText {
    /// Something in the report the user may want to look at.
    public struct Remark: Hashable, Sendable {
        /// What was found.
        public let text: String
        /// The folder of copies that can be ticked all the same, nil for any other remark.
        public let copies: [String]?
        /// The names shortened in the text, whole, for its tooltip; nil where none is.
        public let fullNames: String?

        init(text: String, copies: [String]? = nil, names: [String] = []) {
            self.text = text
            self.copies = copies
            let isShortened = names.contains { ShortName.text($0) != $0 }
            fullNames = isShortened ? names.joined(separator: "\n") : nil
        }
    }

    /// Out of how many the report counts documents placed right.
    private static let outOf = 100.0
    private static let separator = " · "
    /// The most folders a sentence names: the report has to fit a screen.
    private static let mostNamed = 3
    /// The most characters of a folder's name in the column beside another's.
    private static let mostInColumn = 22

    /// A folder below the one pointed at, its year and its month as marks; the folder itself
    /// by its name.
    public static func name(_ folders: [String], below root: String) -> String {
        folders.isEmpty
            ? (root as NSString).lastPathComponent
            : folders.map(SmartFilingPeriods.shown).joined(separator: SmartFilingText.divider)
    }

    // MARK: - In Settings

    /// The line under a folder in Settings: how far reading is, or what was learned from it.
    /// `device` is this Mac's name; another that added the folder is named. `showsSize` says
    /// what is kept of it, for making room (ADR 0192).
    public static func line(
        of learned: SmartFilingKeeper.Learned, on device: String, showsSize: Bool = false
    ) -> String {
        switch learned.status {
        case .waiting: return String(localized: "Waiting to be read", bundle: .module)
        case .reading(let done, let total):
            return String(localized: "Reading… \(done) of \(total)", bundle: .module)
        case .failed(let problem): return SmartFilingText.text(for: problem)
        case .ready: break
        }
        let source = learned.folder.source
        // Those without any text taught it nothing.
        let read = (learned.knowledge?.files.count ?? 0) - (learned.knowledge?.silent.count ?? 0)
        var parts = [
            String(
                localized: "Learned from \(max(read, 0)) documents of \(years(source.years))",
                bundle: .module)
        ]
        if let other = source.device, other != device {
            parts.append(String(localized: "added on \(other)", bundle: .module))
        }
        if showsSize, learned.kept > 0 { parts.append(size(learned.kept)) }
        return parts.joined(separator: separator)
    }

    /// The words before the limit's menu below the folders (ADR 0192).
    public static func room(kept: Int) -> String {
        String(localized: "Storage used: \(size(kept)). Limit:", bundle: .module)
    }

    /// A limit as its menu says it.
    public static func limit(_ bytes: Int) -> String { size(bytes) }

    private static func size(_ bytes: Int) -> String {
        ItemSizeFormatter.bytes(Int64(bytes), locale: .current)
    }

    /// The line under a watched folder: which files get a suggestion.
    public static func line(of watched: WatchedFolder) -> String {
        watched.includesFilesThere
            ? String(
                localized: "New files and files already in this folder get a suggestion",
                bundle: .module)
            : String(localized: "New files in this folder get a suggestion", bundle: .module)
    }

    /// A number of years, all for nil.
    public static func years(_ years: Int?) -> String {
        guard let years else { return String(localized: "all years", bundle: .module) }
        return String(localized: "the last \(years) years", bundle: .module)
    }

    /// Which years are read now and next year, and how many documents are not.
    public static func years(_ selection: SmartFilingSelection) -> String? {
        var parts: [String] = []
        if let years = selection.years {
            // As text, so a year gets no separator of thousands.
            let now = (String(years.lowerBound), String(years.upperBound))
            let next = (String(years.lowerBound + 1), String(years.upperBound + 1))
            parts.append(
                String(
                    localized: "\(now.0) to \(now.1) now; next year \(next.0) to \(next.1).",
                    bundle: .module))
        }
        if selection.earlierDocuments > 0 {
            parts.append(
                String(
                    localized:
                        "\(selection.earlierDocuments) documents of earlier years are not read.",
                    bundle: .module))
        }
        return parts.isEmpty ? nil : parts.joined(separator: " ")
    }

    // MARK: - The report

    /// How well Treewise did with the documents filed before, each taken as if it were new,
    /// and what that means for a new file.
    public static func summary(of learned: SmartFilingKeeper.Learned) -> String {
        guard let report = learned.knowledge?.report, report.asked > 0 else {
            return String(
                localized: "Treewise found too few documents here to practise with.",
                bundle: .module)
        }
        let share = Int(Double(report.right) / Double(report.asked) * outOf)
        return String(
            localized:
                "Treewise practised with \(report.asked) documents you filed before, and picked the right folder for \(report.right) of them (\(share)%).",
            bundle: .module) + " " + outcome(of: report)
    }

    private static func outcome(of report: SmartFilingReport) -> String {
        if report.folders.contains(where: { $0.sureness == .ofOne }) {
            return String(
                localized:
                    "New files get a suggestion automatically when Treewise is certain. Nothing is moved until you file it.",
                bundle: .module)
        }
        if report.folders.contains(where: { $0.sureness == .ofOneOfThree }) {
            return String(
                localized:
                    "That is not reliable enough to suggest one folder for new files automatically, but Treewise can offer a few folders to choose from.",
                bundle: .module)
        }
        return String(
            localized:
                "That is not enough for automatic suggestions. You can still ask for one.",
            bundle: .module)
    }

    /// What asks for a look: copies left out, folders with too little in them, and what could not be read.
    public static func remarks(of learned: SmartFilingKeeper.Learned) -> [Remark] {
        let (source, root) = (learned.folder.source, learned.folder.path)
        var remarks = source.copies.intersection(source.leftOut)
            .map { (name($0, below: root), $0) }
            .sorted { $0.0.localizedStandardCompare($1.0) == .orderedAscending }
            .map { name, folder in
                Remark(
                    text: String(
                        localized:
                            "\(ShortName.text(name)) is left out: its documents look like copies.",
                        bundle: .module), copies: folder, names: [name])
            }
        let report = learned.knowledge?.report
        let few = (report?.folders ?? []).filter { $0.asked == 0 }
        if !few.isEmpty {
            let names = SmartFilingFolderNames(
                of: (report?.folders ?? []).map(\.folders), below: root)
            remarks.append(tooFew(few.map { names.name(of: $0.folders).own }))
        }
        return remarks + notRead(of: learned).map { Remark(text: $0) }
    }

    /// The folders with too little to learn from: by name, or how many there are, as the
    /// list has them all.
    private static func tooFew(_ names: [String]) -> Remark {
        guard names.count <= mostNamed else {
            return Remark(
                text: String(
                    localized: "\(names.count) folders have too few documents to learn from.",
                    bundle: .module))
        }
        let short = names.map { ShortName.text($0) }.formatted(.list(type: .and))
        return Remark(
            text: String(localized: "Too few documents to learn from: \(short).", bundle: .module),
            names: names)
    }

    private static func notRead(of learned: SmartFilingKeeper.Learned) -> [String] {
        var lines: [String] = []
        let silent = learned.knowledge?.silent.count ?? 0
        if silent > 0 {
            lines.append(
                String(
                    localized:
                        "Treewise could not read any text in \(silent) documents and skipped them.",
                    bundle: .module))
        }
        guard let tree = learned.tree else { return lines }
        let selection = SmartFilingSelection(of: tree, by: learned.folder.source)
        let online = selection.files.count { tree.onlyOnline.contains($0.key) }
        if online > 0 {
            lines.append(
                String(
                    localized: "\(online) documents are only in the cloud and are not read.",
                    bundle: .module))
        }
        if !tree.unreadable.isEmpty {
            lines.append(
                String(
                    localized: "\(tree.unreadable.count) folders could not be opened.",
                    bundle: .module))
        }
        let others = selection.otherTypes.values.reduce(0, +)
        if others > 0 {
            lines.append(
                String(
                    localized: "\(others) files are of a type Treewise does not learn from.",
                    bundle: .module))
        }
        return lines
    }

    /// The folders of a report, those with the most documents placed wrong for their number
    /// first, as they ask for a look, and those with too few to tell last.
    public static func worstFirst(_ report: SmartFilingReport) -> [SmartFilingReport.Folder] {
        func share(_ folder: SmartFilingReport.Folder) -> Double {
            folder.asked == 0 ? 2 : Double(folder.right) / Double(folder.asked)
        }
        return report.folders.sorted { first, second in
            let (one, other) = (share(first), share(second))
            guard one == other else { return one < other }
            return first.folders.joined(separator: "/")
                .localizedStandardCompare(second.folders.joined(separator: "/"))
                == .orderedAscending
        }
    }

    /// The folder most of a folder's misplaced documents were taken to belong in, and how
    /// many: `Insurance (6)`; nil where there is none.
    public static func confusedWith(
        _ folder: SmartFilingReport.Folder, in report: SmartFilingReport,
        names: SmartFilingFolderNames
    ) -> (text: String, way: String)? {
        let own = report.mixups.filter { $0.folders == folder.folders }
        guard let most = own.max(by: { $0.documents < $1.documents }) else { return nil }
        let name = names.name(of: most.takenFor)
        return ("\(ShortName.text(name.own, most: mostInColumn)) (\(most.documents))", name.way)
    }

    /// How many of a folder's documents Treewise put there when it practised; nil where there
    /// were too few.
    public static func score(_ folder: SmartFilingReport.Folder) -> String? {
        guard folder.asked > 0 else { return nil }
        return String(localized: "\(folder.right) of \(folder.asked)", bundle: .module)
    }

    /// What a folder's score means, in a sentence.
    public static func meaning(
        ofScoreOf folder: SmartFilingReport.Folder, below root: String
    ) -> String? {
        guard folder.asked > 0 else { return nil }
        let name = name(folder.folders, below: root)
        return String(
            localized:
                "Of the \(folder.asked) documents in “\(name)”, Treewise would have put \(folder.right) there too.",
            bundle: .module)
    }
}
