import AppKit
import TreewiseCore
import TreewiseUI

/// The list's columns, in order; which of them beside the name show is the user's choice
/// (ADR 0127).
enum FileTableColumn: String, CaseIterable {
    case name, folder, dateModified, dateCreated, dateAdded, size, kind, git

    /// The column the user shows or hides; `nil` for the name, which always shows, and the
    /// folder, which shows for a search's results (ADR 0202).
    var folderColumn: FolderColumn? {
        switch self {
        case .name, .folder: nil
        case .dateModified: .dateModified
        case .dateCreated: .dateCreated
        case .dateAdded: .dateAdded
        case .size: .size
        case .kind: .kind
        case .git: .git
        }
    }

    /// The column's identifier in the table view.
    var identifier: NSUserInterfaceItemIdentifier { NSUserInterfaceItemIdentifier(rawValue) }

    /// The sort column it stands for.
    var sortColumn: SortColumn {
        switch self {
        case .name: .name
        case .folder: .folder
        case .dateModified: .dateModified
        case .dateCreated: .dateCreated
        case .dateAdded: .dateAdded
        case .size: .size
        case .kind: .kind
        case .git: .git
        }
    }

    /// The header title.
    var title: String {
        switch self {
        case .name: String(localized: "Name", comment: "List column")
        case .folder: String(localized: "Folder", comment: "List column")
        case .dateModified: String(localized: "Date Modified", comment: "List column")
        case .dateCreated: String(localized: "Date Created", comment: "List column")
        case .dateAdded: String(localized: "Date Added", comment: "List column")
        case .size: String(localized: "Size", comment: "List column")
        case .kind: String(localized: "Kind", comment: "List column")
        case .git: String(localized: "Git", comment: "List column of an item's state in git")
        }
    }

    /// The width the column starts with.
    var initialWidth: CGFloat {
        switch self {
        case .name: 280
        case .folder: 180
        case .dateModified, .dateCreated, .dateAdded: 170
        case .size: 80
        case .kind: 150
        case .git: 90
        }
    }

    /// The narrowest the column gets when the list narrows: the name gives way first, as
    /// in Finder, then the list scrolls sideways.
    var minimumWidth: CGFloat {
        switch self {
        case .name: 120
        case .folder: 80
        case .dateModified, .dateCreated, .dateAdded: 110
        case .size: 60
        case .kind: 80
        case .git: 60
        }
    }

    init(_ column: SortColumn) {
        self =
            switch column {
            case .name: .name
            case .folder: .folder
            case .dateModified: .dateModified
            case .dateCreated: .dateCreated
            case .dateAdded: .dateAdded
            case .size: .size
            case .kind: .kind
            case .git: .git
            }
    }

    /// Makes the table column, sortable by clicking its header.
    @MainActor
    func makeTableColumn() -> NSTableColumn {
        let column = NSTableColumn(identifier: identifier)
        column.title = title
        column.width = initialWidth
        column.minWidth = minimumWidth
        // Only the name follows the list's width; the others keep theirs until dragged.
        column.resizingMask =
            self == .name ? [.autoresizingMask, .userResizingMask] : .userResizingMask
        column.sortDescriptorPrototype = NSSortDescriptor(key: rawValue, ascending: true)
        if self == .size { column.headerCell.alignment = .right }
        return column
    }
}
