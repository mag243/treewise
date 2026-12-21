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
        @MainActor ([FileItem], SmartFilingDestination) async -> [FileItem.ID: String]

    /// One file in the review.
    public struct Entry: Identifiable, Hashable, Sendable {
        /// What Treewise proposed for it.
        public let proposal: SmartFilingProposal
        /// The folder it goes to, or nil while it has none.
        public internal(set) var destination: SmartFilingDestination?
        /// The name it gets there, as a person reads it.
        public internal(set) var name: String
        /// Whether the user typed that name, so another folder leaves it as it is.
        public internal(set) var isNameTyped = false
        /// Whether it is filed with the others; the user can leave a file out.
        public internal(set) var isIncluded = true

        public var id: FileItem.ID { proposal.item.id }
        /// The file.
        public var item: FileItem { proposal.item }
        /// Whether its name cannot be used.
        public var hasInvalidName: Bool {
            !FileName.isValid(ProposedName.diskName(fromShown: name))
        }
        /// Whether it is filed now: it has a folder and a name, and is not left out.
        public var isFiled: Bool { isIncluded && destination != nil && !hasInvalidName }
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

    /// Creates a review of these proposals. Call `start()` to name the files.
    public init(_ proposals: [SmartFilingProposal], nameThere: @escaping NameThere) {
        entries = proposals.map {
            Entry(
                proposal: $0, destination: $0.isInPlace ? nil : $0.only,
                name: ProposedName.shownName(fromDisk: $0.item.name))
        }
        self.nameThere = nameThere
    }

    /// A review of the same files as they are now, to change without changing this one.
    public func copy() -> SmartFilingReviewModel {
        let copy = SmartFilingReviewModel([], nameThere: nameThere)
        copy.entries = entries
        return copy
    }

    /// Names every file that has a folder.
    public func start() async {
        for entry in entries { await rename(entry.id) }
    }

    /// The groups in the order they show: first where the user has to choose, then the
    /// folders by the order of their files, last what Treewise does not know.
    public var groups: [Group] {
        let open = entries.filter { $0.destination == nil }
        let several = open.filter { !$0.proposal.several.isEmpty }
        let unknown = open.filter { $0.proposal.several.isEmpty }
        return (several.isEmpty ? [] : [.several(several)])
            + folders.map { folder in
                .folder(folder, entries.filter { $0.destination?.folder == folder.folder })
            }
            + (unknown.isEmpty ? [] : [.unknown(unknown)])
    }

    /// The folders files go to, each once.
    public var folders: [SmartFilingDestination] {
        var seen: Set<FileItem.ID> = []
        return entries.compactMap(\.destination).filter { seen.insert($0.folder).inserted }
    }

    /// The files that are filed now.
    public var filed: [Entry] { entries.filter(\.isFiled) }

    /// The one folder all files go to, for the bar to file them at once.
    public var onlyFolder: SmartFilingDestination? {
        entries.allSatisfy { $0.destination != nil } && folders.count == 1 ? folders[0] : nil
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

    /// Sends files to another folder, and names them by the pattern there.
    public func choose(_ destination: SmartFilingDestination, for ids: some Sequence<FileItem.ID>)
        async
    {
        let ids = Array(ids)
        for id in ids { update(id) { $0.destination = destination } }
        for id in ids { await rename(id) }
    }

    /// Gives a file the name the user typed.
    public func setName(_ name: String, of id: FileItem.ID) {
        update(id) {
            $0.name = FileName.onOneLine(name)
            $0.isNameTyped = true
        }
    }

    /// Has a file keep the name it has.
    public func keepName(of id: FileItem.ID) {
        update(id) {
            $0.name = ProposedName.shownName(fromDisk: $0.item.name)
            $0.isNameTyped = true
        }
    }

    /// Leaves a file out, or takes it back in.
    public func setIncluded(_ isIncluded: Bool, for id: FileItem.ID) {
        update(id) { $0.isIncluded = isIncluded }
    }

    private func rename(_ id: FileItem.ID) async {
        guard let entry = entries.first(where: { $0.id == id }), !entry.isNameTyped,
            let destination = entry.destination
        else { return }
        guard let name = await nameThere([entry.item], destination)[id] else { return }
        update(id) {
            // The user may have chosen another folder or typed a name meanwhile.
            guard $0.destination == destination, !$0.isNameTyped else { return }
            $0.name = name
        }
    }

    private func update(_ id: FileItem.ID, _ change: (inout Entry) -> Void) {
        guard let index = entries.firstIndex(where: { $0.id == id }) else { return }
        change(&entries[index])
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
