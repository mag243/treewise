import Foundation
import Observation
import TreewiseCore

/// The folders Move to… and Copy to… offer, as a tree in one sheet (ADR 0180): the recent
/// targets, the favorites and the locations, each folder opened in place by its arrow, and
/// the one row chosen as the target.
///
/// Invariant: the chosen row is one of the rows shown.
@MainActor
@Observable
public final class MoveTargetTree {
    /// A part of the sheet, with its own top folders.
    public enum Section: Hashable, Sendable, CaseIterable {
        case recent
        case favorites
        case locations
    }

    /// A folder as the sheet shows it.
    public struct Row: Identifiable, Hashable, Sendable {
        /// The section and the folders from its top folder down, so a folder that shows
        /// twice is two rows.
        public let id: String
        public let folder: FileItem
        /// How many folders it is below its section's top folder.
        public let depth: Int
        /// Whether its folders show beneath it.
        public let isOpen: Bool
        /// Whether it has an arrow: it holds folders, or does not say until it is opened.
        public let hasArrow: Bool
        /// Whether the items may go into it.
        public let isAllowed: Bool
        /// Whether the items are in it already, which is why they may not go into it.
        public let holdsItems: Bool
    }

    private let subfolders: @MainActor (FileItem.ID) async -> [FileItem]
    private let presence: @MainActor (FileItem.ID) async -> SubfolderPresence
    private let allows: @MainActor (FileItem) -> Bool
    private let holds: @MainActor (FileItem) -> Bool

    private var tops: [Section: [FileItem]] = [:]
    /// The rows whose folders show, by their ids.
    private var open: Set<String> = []
    /// The folders below the rows that were opened, by the rows' ids.
    private var below: [String: [FileItem]] = [:]
    /// The folders known to hold no folders.
    private var bare: Set<FileItem.ID> = []
    private var chosenRow: Row?

    /// A tree that reads a folder's folders with `subfolders`, asks whether it holds any
    /// with `presence`, asks `allows` whether the items may go into a folder, and `holds`
    /// whether they are in it already.
    public init(
        subfolders: @escaping @MainActor (FileItem.ID) async -> [FileItem],
        presence: @escaping @MainActor (FileItem.ID) async -> SubfolderPresence,
        allows: @escaping @MainActor (FileItem) -> Bool,
        holds: @escaping @MainActor (FileItem) -> Bool
    ) {
        self.subfolders = subfolders
        self.presence = presence
        self.allows = allows
        self.holds = holds
    }

    /// The folder chosen as the target, or nil while none is.
    public var chosen: FileItem? { chosenRow?.folder }

    /// Whether `row` is the one chosen.
    public func isChosen(_ row: Row) -> Bool { chosenRow?.id == row.id }

    /// Shows the sections' top folders; a single location starts open, so its folders
    /// show at once.
    public func show(recent: [FileItem], favorites: [FileItem], locations: [FileItem]) async {
        tops = [.recent: recent, .favorites: favorites, .locations: locations]
        await note(recent + favorites + locations)
        if locations.count == 1, let only = rows(in: .locations).first, only.hasArrow {
            await toggle(only)
        }
    }

    /// The rows of `section`, each open folder's folders beneath it.
    public func rows(in section: Section) -> [Row] {
        var rows: [Row] = []
        for folder in tops[section] ?? [] {
            add(folder, id: "\(section)/\(folder.id.rawValue)", depth: 0, to: &rows)
        }
        return rows
    }

    private func add(_ folder: FileItem, id: String, depth: Int, to rows: inout [Row]) {
        let isOpen = open.contains(id)
        rows.append(
            Row(
                id: id, folder: folder, depth: depth, isOpen: isOpen,
                hasArrow: !bare.contains(folder.id), isAllowed: allows(folder),
                holdsItems: holds(folder)))
        guard isOpen else { return }
        for child in below[id] ?? [] {
            add(child, id: "\(id)\n\(child.id.rawValue)", depth: depth + 1, to: &rows)
        }
    }

    /// Opens `row` in place, or closes it with everything below it. A choice that closing
    /// would hide is taken away.
    public func toggle(_ row: Row) async {
        if open.contains(row.id) {
            open = open.filter { $0 != row.id && !$0.hasPrefix(row.id + "\n") }
            if let chosenRow, chosenRow.id.hasPrefix(row.id + "\n") { self.chosenRow = nil }
            return
        }
        let folders = await subfolders(row.folder.id)
        below[row.id] = folders
        if folders.isEmpty {
            bare.insert(row.folder.id)
            return
        }
        await note(folders)
        open.insert(row.id)
    }

    /// Chooses `row` as the target, or takes the choice away when it is the one chosen. A
    /// row the items may not go into is not chosen.
    public func choose(_ row: Row) {
        guard row.isAllowed else { return }
        chosenRow = isChosen(row) ? nil : row
    }

    /// Notes which of `folders` hold no folders.
    private func note(_ folders: [FileItem]) async {
        for folder in folders where await presence(folder.id) == .absent {
            bare.insert(folder.id)
        }
    }
}
