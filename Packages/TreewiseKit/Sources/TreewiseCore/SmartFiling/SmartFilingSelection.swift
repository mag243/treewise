import Foundation

/// What of a folder pointed at is read, and what the sheet with its folders shows (ADR 0186).
public struct SmartFilingSelection: Hashable, Sendable {
    /// A folder to tick: one line for a folder every year has.
    public struct Line: Hashable, Sendable {
        /// The folder below the one pointed at, its year and its month, quarter or half
        /// marked (ADR 0190).
        public let folder: [String]
        /// How many documents are in it in the years read, not counting those in the folders
        /// in it.
        public let documents: Int
        /// Whether it is read.
        public let isRead: Bool
        /// Whether it is left out with a folder it is in, or by name, so that its own tick
        /// cannot bring it back.
        public let isLeftOutAbove: Bool
    }

    /// The documents that are read.
    public let files: [SmartFilingFile]
    /// The folders with documents, as Finder orders their names.
    public let lines: [Line]
    /// How many documents are of years before those read.
    public let earlierDocuments: Int
    /// The years read, nil for a folder without years or when all are read.
    public let years: ClosedRange<Int>?
    /// How many files of other types are where Treewise reads, by extension.
    public let otherTypes: [String: Int]

    /// What `source` selects of `tree`.
    public init(of tree: SmartFilingTree, by source: SmartFilingSource) {
        let scope = SmartFilingScope(source, folders: tree.folders)
        // The lines are the same whatever is ticked, but for the years read.
        var all = source
        all.leftOut = []
        all.leftOutNames = []
        let anyFolder = SmartFilingScope(all, folders: tree.folders)
        let byFolder = Dictionary(grouping: tree.files, by: \.folders)
        files = byFolder.filter { scope.reads($0.key) }.flatMap(\.value)
        var documents: [[String]: Int] = [:]
        var earlier = 0
        for (folder, files) in byFolder {
            let marked = scope.marked(folder)
            if scope.reads(folder) || SmartFilingScope.leaves(out: marked, in: source) {
                if anyFolder.reads(folder) { documents[marked, default: 0] += files.count }
            } else {
                earlier += files.count
            }
        }
        earlierDocuments = earlier
        lines = documents.map { folder, count in
            let isRead = !SmartFilingScope.leaves(out: folder, in: source)
            return Line(
                folder: folder, documents: count, isRead: isRead,
                isLeftOutAbove: !isRead && Self.isLeftOutAbove(folder, in: source))
        }
        .sorted { Self.isBefore($0.folder, $1.folder) }
        years = scope.years
        otherTypes = tree.otherTypes.filter { scope.reads($0.key) }.values
            .reduce(into: [:]) { $0.merge($1, uniquingKeysWith: +) }
    }

    private static func isLeftOutAbove(_ folder: [String], in source: SmartFilingSource) -> Bool {
        var others = source
        others.leftOut.remove(folder)
        return SmartFilingScope.leaves(out: folder, in: others)
    }

    private static func isBefore(_ one: [String], _ other: [String]) -> Bool {
        for (name, otherName) in zip(one, other) where name != otherName {
            return name.localizedStandardCompare(otherName) == .orderedAscending
        }
        return one.count < other.count
    }
}
