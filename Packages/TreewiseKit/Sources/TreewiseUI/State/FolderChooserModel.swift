import Foundation
import Observation
import TreewiseCore

/// The window that chooses a folder (ADR 0204): the folder shown with those in it, the field
/// of Go to Folder over it, and for Move to and Copy to what goes along.
@MainActor
@Observable
public final class FolderChooserModel {
    /// What Move to or Copy to sends: `checked` of the `items` in the folder `from`.
    public struct Sending {
        public let mode: TransferMode
        public let from: FileItem.ID
        public let items: [FileItem]
        public var checked: Set<FileItem.ID>

        public init(
            mode: TransferMode, from: FileItem.ID, items: [FileItem], checked: Set<FileItem.ID>
        ) {
            self.mode = mode
            self.from = from
            self.items = items
            self.checked = checked
        }
    }

    /// Why the folder cannot be chosen.
    public enum Problem: Sendable {
        case nothingChecked
        /// What is moved is in that folder already.
        case alreadyThere
        case intoItself
    }

    public private(set) var sending: Sending?
    /// The folder shown.
    public private(set) var shown: FileItem.ID
    /// The folders in it, by name.
    public private(set) var folders: [FileItem] = []
    /// The folder selected in the list; nil chooses the one shown.
    public private(set) var selected: FileItem.ID?
    /// Whether the list has the favorites and locations in place of a folder's.
    public private(set) var showsPlaces = false
    public private(set) var favorites: [FileItem] = []
    public private(set) var locations: [FileItem] = []
    /// Whether the field's list is open over the folders.
    public private(set) var isFieldOpen = false
    /// The field, with what it finds.
    public let field: GoToFolderModel

    @ObservationIgnored private let fileSystem: any FileSystemProviding
    @ObservationIgnored private let showsHiddenFiles: Bool

    public init(
        startingAt folder: FileItem.ID, sending: Sending?, field: GoToFolderModel,
        fileSystem: any FileSystemProviding, showsHiddenFiles: Bool
    ) {
        shown = folder
        self.sending = sending
        self.field = field
        self.fileSystem = fileSystem
        self.showsHiddenFiles = showsHiddenFiles
    }

    /// Reads the folder it opens with, and the places.
    public func start() async {
        await show(shown)
        favorites = (try? await fileSystem.favorites()) ?? []
        locations = (try? await fileSystem.locations()) ?? []
        await field.leaveOutGone()
    }

    // MARK: Where to

    /// The folder that would be chosen now: the one marked in the field, else the one
    /// selected in the list, else the one shown. None while what is typed fits no folder, so
    /// Return does not take another one.
    public var target: FileItem.ID? {
        if isFieldOpen {
            if let marked = field.markedRow { return marked.id }
            if !field.query.isEmpty { return nil }
        }
        return selected ?? (showsPlaces ? nil : shown)
    }

    /// Why `target` cannot be chosen.
    public var problem: Problem? {
        guard let sending else { return nil }
        if sending.checked.isEmpty { return .nothingChecked }
        guard let target else { return nil }
        if isInChecked(target) { return .intoItself }
        return sending.mode == .move && target == sending.from ? .alreadyThere : nil
    }

    /// Whether there is a folder that can be chosen.
    public var canChoose: Bool { target != nil && problem == nil }

    /// Whether `folder` goes along itself, so nothing can go into it.
    public func isDimmed(_ folder: FileItem.ID) -> Bool { isInChecked(folder) }

    private func isInChecked(_ folder: FileItem.ID) -> Bool {
        guard let sending else { return false }
        return sending.checked.contains {
            folder == $0 || folder.rawValue.hasPrefix($0.rawValue + "/")
        }
    }

    /// Shows the folders in `folder`; one that cannot be read leaves the list as it is.
    public func show(_ folder: FileItem.ID) async {
        guard let items = try? await fileSystem.contents(of: folder) else { return }
        shown = folder
        field.shown = folder
        selected = nil
        showsPlaces = false
        folders =
            items.filter { $0.kind == .folder && (showsHiddenFiles || !$0.isHidden) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// Shows the favorites and the locations.
    public func showPlaces() {
        selected = nil
        showsPlaces = true
    }

    /// Selects a folder in the list, or none; one that goes along itself cannot be.
    public func select(_ folder: FileItem.ID?) {
        selected = folder.flatMap { isDimmed($0) ? nil : $0 }
    }

    // MARK: The field

    /// Opens the field's list, with the recent folders until something is typed.
    public func openField() {
        guard !isFieldOpen else { return }
        isFieldOpen = true
        Task { await field.prepare() }
    }

    /// Closes the field's list and empties the field.
    public func closeField() {
        isFieldOpen = false
        field.text = ""
    }

    /// Goes to the folder marked in the field, to look inside.
    public func showMarked() async {
        guard let marked = await field.chosenRow()?.id else { return }
        closeField()
        await show(marked)
    }

    // MARK: What goes along

    /// What goes along, in the list's order.
    public var checkedItems: [FileItem] {
        guard let sending else { return [] }
        return sending.items.filter { sending.checked.contains($0.id) }
    }

    /// Has an item go along, or not.
    public func setChecked(_ item: FileItem.ID, _ isOn: Bool) {
        if isOn { sending?.checked.insert(item) } else { sending?.checked.remove(item) }
        if let selected, isDimmed(selected) { self.selected = nil }
    }

    /// Has everything go along, or nothing.
    public func setAllChecked(_ isOn: Bool) {
        let all = Set(sending?.items.map(\.id) ?? [])
        sending?.checked = isOn ? all : []
        if let selected, isDimmed(selected) { self.selected = nil }
    }
}
