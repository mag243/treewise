import Foundation
import Observation
import TreewiseCore

/// Files about to be filed, each with its folder and its name there, for the bar above the
/// list and for the review of several files (ADR 0185, ADR 0188).
@MainActor
@Observable
public final class SmartFilingReviewModel {
    /// Gives the names files get in a folder when they are filed there together.
    public typealias NameThere =
        @MainActor ([FileItem], SmartFilingDestination) async -> SmartFilingNaming

    /// One file in the review.
    public struct Entry: Identifiable, Hashable, Sendable {
        /// What Treewise proposed for it.
        public let proposal: SmartFilingProposal
        /// The folder it goes to, or nil while it has none.
        public internal(set) var destination: SmartFilingDestination?
        /// The name it gets there, as a person reads it.
        public internal(set) var name: String
        /// Whether the user chose that name, by typing it or keeping the file's own, so the
        /// folder's pattern leaves it as it is.
        public internal(set) var isNameChosen = false
        /// Whether it is filed with the others; the user can leave a file out.
        public internal(set) var isIncluded = true
        /// Whether a file before it goes to the same folder under the same name, so it waits
        /// for another name (ADR 0064).
        public internal(set) var clashes = false
        /// The parts of its name the fields of its folder's pattern filled in; none for a
        /// name the user chose (ADR 0188).
        public internal(set) var marks: [SmartFilingNaming.Mark] = []
        /// What there is to check about the period in its name, as Suggest Names says it (ADR
        /// 0207); it is filed all the same. None for a name the user chose.
        public internal(set) var periodNote: NameTemplate.PeriodNote?

        public var id: FileItem.ID { proposal.item.id }
        /// The file.
        public var item: FileItem { proposal.item }
        /// Whether there are folders to choose from for it; where there are none, the user
        /// is asked for one at once.
        public var offersFolders: Bool { !proposal.destinations.isEmpty || destination != nil }
        /// Whether its name cannot be used.
        public var hasInvalidName: Bool {
            !FileName.isValid(ProposedName.diskName(fromShown: name))
        }
        /// Whether it is filed now: it has a folder and a name, and is not left out.
        public var isFiled: Bool {
            isIncluded && destination != nil && !hasInvalidName && !clashes
        }
    }

    /// Files that show together.
    public enum Group: Hashable, Sendable {
        /// Files of one of three folders, where the user has to choose.
        case several([Entry])
        /// Files that go to one folder.
        case folder(SmartFilingDestination, [Entry])
        /// Files Treewise does not know the folder of, which stay where they are.
        case unknown([Entry])
    }

    /// The files, in the order they were given.
    public private(set) var entries: [Entry]

    @ObservationIgnored private let nameThere: NameThere
    /// The pattern of each folder, by its latest naming.
    private var patterns: [FileItem.ID: String] = [:]
    /// Why each folder without a pattern has none.
    private var withoutPatterns: [FileItem.ID: String] = [:]
    /// How often each folder's files were named, so only the latest naming of a folder is
    /// shown when files came and went meanwhile.
    @ObservationIgnored private var namings: [FileItem.ID: Int] = [:]

    /// Creates a review of these proposals. Call `start()` to name the files.
    public init(_ proposals: [SmartFilingProposal], nameThere: @escaping NameThere) {
        entries = proposals.map {
            Entry(
                proposal: $0, destination: $0.isInPlace ? nil : $0.only,
                name: ProposedName.shownName(fromDisk: $0.item.name))
        }
        self.nameThere = nameThere
        markClashes()
    }

    /// A review of the same files as they are now, to change without changing this one.
    public func copy() -> SmartFilingReviewModel {
        let copy = SmartFilingReviewModel([], nameThere: nameThere)
        copy.entries = entries
        copy.patterns = patterns
        copy.withoutPatterns = withoutPatterns
        return copy
    }

    /// Names every file that has a folder, the files of one folder together (ADR 0188).
    public func start() async {
        for folder in folders { await rename(in: folder) }
    }

    /// The groups in the order they show: first where the user has to choose, then the
    /// folders by the order of their files, last what Treewise does not know.
    public var groups: [Group] {
        let open = entries.filter { $0.destination == nil }
        let several = open.filter { !$0.proposal.several.isEmpty }
        let unknown = open.filter { $0.proposal.several.isEmpty }
        return (several.isEmpty ? [] : [.several(several)])
            + folders.map { folder in
                .folder(
                    folder, Self.byName(entries.filter { $0.destination?.folder == folder.folder }))
            }
            + (unknown.isEmpty ? [] : [.unknown(unknown)])
    }

    /// The folders files go to, each once.
    public var folders: [SmartFilingDestination] {
        var seen: Set<FileItem.ID> = []
        return entries.compactMap(\.destination).filter { seen.insert($0.folder).inserted }
    }

    /// The pattern `folder`'s files are named by, as the user wrote it; nil where it shows
    /// none.
    public func pattern(of folder: SmartFilingDestination) -> String? {
        patterns[folder.folder]
    }

    /// Why `folder` has no pattern its files are named by; nil where it has one (ADR 0194).
    public func withoutPattern(of folder: SmartFilingDestination) -> String? {
        withoutPatterns[folder.folder]
    }

    /// The files that are filed now.
    public var filed: [Entry] { entries.filter(\.isFiled) }

    /// The one folder all files go to, for the bar to file them at once; nil while a file
    /// waits for another name, which the review shows.
    public var onlyFolder: SmartFilingDestination? {
        entries.allSatisfy { $0.destination != nil && !$0.clashes } && folders.count == 1
            ? folders[0] : nil
    }

    /// What filing has to do.
    public var moves: [SmartFilingMove] {
        filed.compactMap { entry in
            entry.destination.map {
                SmartFilingMove(
                    item: entry.item, root: $0.root, path: $0.path,
                    name: ProposedName.diskName(fromShown: entry.name),
                    nameSettings: $0.nameSettings)
            }
        }
    }

    /// Sends files to another folder, and names them by the pattern there; the files of the
    /// folders they left are named again, so their series has no gap.
    public func choose(_ destination: SmartFilingDestination, for ids: some Sequence<FileItem.ID>)
        async
    {
        let ids = Set(ids)
        let left = entries.filter { ids.contains($0.id) }.compactMap(\.destination)
        for id in ids {
            update(id) {
                $0.destination = destination
                $0.marks = []
                $0.periodNote = nil
            }
        }
        var named: Set<FileItem.ID> = []
        for folder in [destination] + left where named.insert(folder.folder).inserted {
            await rename(in: folder)
        }
    }

    /// Gives a file the name the user typed.
    public func setName(_ name: String, of id: FileItem.ID) {
        update(id) {
            $0.name = FileName.onOneLine(name)
            $0.marks = []
            $0.periodNote = nil
            $0.isNameChosen = true
        }
    }

    /// Has a file keep the name it has.
    public func keepName(of id: FileItem.ID) {
        update(id) {
            $0.name = ProposedName.shownName(fromDisk: $0.item.name)
            $0.marks = []
            $0.periodNote = nil
            $0.isNameChosen = true
        }
    }

    /// Leaves a file out, or takes it back in.
    public func setIncluded(_ isIncluded: Bool, for id: FileItem.ID) {
        update(id) { $0.isIncluded = isIncluded }
    }

    /// Names the files going to `folder` together, in the order they show; a name typed or
    /// kept stays out.
    private func rename(in folder: SmartFilingDestination) async {
        let group = entries.filter { $0.destination?.folder == folder.folder && !$0.isNameChosen }
        guard !group.isEmpty else { return }
        let naming = namings[folder.folder, default: 0] + 1
        namings[folder.folder] = naming
        let names = await nameThere(group.map(\.item), folder)
        // Files may have come to the folder or gone meanwhile, and named it again.
        guard namings[folder.folder] == naming else { return }
        patterns[folder.folder] = names.pattern
        withoutPatterns[folder.folder] = names.withoutPattern
        for entry in group {
            guard let name = names.names[entry.id] else { continue }
            update(entry.id) {
                // The user may have chosen another folder or typed a name meanwhile.
                guard $0.destination?.folder == folder.folder, !$0.isNameChosen else { return }
                $0.name = name.text
                $0.marks = name.marks
                $0.periodNote = name.periodNote
            }
        }
    }

    private func update(_ id: FileItem.ID, _ change: (inout Entry) -> Void) {
        guard let index = entries.firstIndex(where: { $0.id == id }) else { return }
        change(&entries[index])
        markClashes()
    }

    /// The files in the order of their names, as Suggest Names takes them, so a series
    /// counts on down the list.
    private static func byName(_ entries: [Entry]) -> [Entry] {
        entries.sorted {
            $0.item.name.localizedStandardCompare($1.item.name) == .orderedAscending
        }
    }

    /// Marks each file that goes to a folder under a name a file above it goes there
    /// under; the first keeps it (ADR 0064). A file left out takes no name.
    private func markClashes() {
        var taken: Set<[String]> = []
        for entry in Self.byName(entries) {
            guard let index = entries.firstIndex(where: { $0.id == entry.id }) else { continue }
            let key = entry.destination.map {
                [$0.folder.rawValue, ProposedName.comparisonKey(ofShown: entry.name)]
            }
            let clashes = entry.isIncluded && key.map { !taken.insert($0).inserted } == true
            if entries[index].clashes != clashes { entries[index].clashes = clashes }
        }
    }
}

extension SmartFilingDestination {
    /// A folder the user chose, whatever Treewise knows of it.
    public init(chosen folder: FileItem.ID) {
        self.init(
            root: folder, path: [], isNew: false, year: nil, share: 0, documents: 0,
            documentsOfSender: 0)
    }
}
