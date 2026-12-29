import SwiftUI
import TreewiseCore
import TreewiseUI

/// The folders Go to Folder found, each group under its heading, and below them whether it is
/// still looking or found none (ADR 0213). For a list: the sidebar's, or the sheet's.
struct GoToFolderResults: View {
    let model: GoToFolderModel
    let settings: BrowserSettings
    let open: (FileItem.ID) -> Void

    var body: some View {
        let marks = NameServices.folderPatterns.marks(settings)
        ForEach(groups) { group in
            Section {
                ForEach(group.rows) { row in
                    GoToFolderRow(
                        row: row, query: model.query, mark: marks[row.id],
                        isMarked: row.id == model.markedRow?.id
                    ) { open(row.id) }
                }
            } header: {
                if let title = Self.title(of: group.group) { Text(verbatim: title) }
            }
        }
        if model.foundNothing || model.isLooking {
            Section {
                Text(verbatim: status)
                    .foregroundStyle(.secondary)
                    .listRowBackground(Color.clear)
                    // The UI tests find it by it.
                    .accessibilityIdentifier("goToFolderStatus")
            }
        }
    }

    private var status: String {
        guard model.foundNothing else {
            return String(localized: "Looking for more folders…")
        }
        let typed = ShortName.text(model.text.trimmingCharacters(in: .whitespaces))
        return String(localized: "No folder for “\(typed)”")
    }

    /// Rows that follow each other and belong together.
    private struct RowGroup: Identifiable {
        let group: GoToFolderModel.Group
        var rows: [GoToFolderModel.Row]
        var id: FileItem.ID? { rows.first?.id }
    }

    private var groups: [RowGroup] {
        model.rows.reduce(into: []) { groups, row in
            if groups.last?.group == row.group {
                groups[groups.count - 1].rows.append(row)
            } else {
                groups.append(RowGroup(group: row.group, rows: [row]))
            }
        }
    }

    /// The heading of `group`; none for the folder a typed path names.
    private static func title(of group: GoToFolderModel.Group) -> String? {
        switch group {
        case .here: String(localized: "In This Folder")
        case .recent: String(localized: "Recent")
        case .favorite: String(localized: "Favorites")
        case .other: String(localized: "Other Folders")
        case .inside(let name): String(localized: "In “\(name)”")
        case .path: nil
        }
    }
}

/// A folder found: its icon with its mark, its name, and where it is below that, with the
/// pieces typed marked in both.
private struct GoToFolderRow: View {
    private static let separator = " ▸ "
    private static let foundTint = 0.35
    private static let markedTint = 0.18

    let row: GoToFolderModel.Row
    let query: FolderQuery
    let mark: FolderMark?
    /// Whether Return opens it.
    let isMarked: Bool
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            Label {
                VStack(alignment: .leading) {
                    Text(found(in: row.name)).saysFolderMark(mark)
                    if !row.above.isEmpty {
                        Text(found(in: row.above.joined(separator: Self.separator)))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                .lineLimit(1)
                .truncationMode(.middle)
            } icon: {
                Image(systemName: "folder").folderMark(mark?.shows).foregroundStyle(.tint)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .listRowBackground(isMarked ? Color.accentColor.opacity(Self.markedTint) : nil)
        .accessibilityAddTraits(isMarked ? .isSelected : [])
        // The UI tests find it by it.
        .accessibilityIdentifier("goToFolder-\(row.name)")
    }

    /// `text` with the pieces typed on the colour of found text.
    private func found(in text: String) -> AttributedString {
        var shown = AttributedString(text)
        for mark in query.marks(in: text) {
            guard let range = Range(mark, in: shown) else { continue }
            shown[range].backgroundColor = Color.yellow.opacity(Self.foundTint)
        }
        return shown
    }
}
