import SwiftUI
import TreewiseCore
import TreewiseUI

/// A row of a narrow folder (ADR 0116): the item's name with its icon, and the date and size
/// beneath it; a folder's row ends in a chevron, as it opens.
struct FolderNarrowRow: View {
    /// The room the icon takes, so the names line up.
    private static let iconWidth: CGFloat = 28

    let item: FileItem
    let showsExtensions: Bool
    /// What is kept for the folder that its icon has a mark for (ADR 0210).
    let mark: FolderMark?
    /// Where a search's result is (ADR 0202); `nil` in a folder's own list.
    var place: String?

    private let formats = ItemFormats()

    var body: some View {
        HStack {
            FileIcon(item: item, mark: mark?.shows)
                .frame(width: Self.iconWidth)
            VStack(alignment: .leading) {
                Text(DisplayName.text(for: item, showsExtension: showsExtensions))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .saysFolderMark(mark)
                if let place {
                    // Cut at its start, as the folder the item is in stands last.
                    Text(verbatim: place)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.head)
                }
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            OnlyOnlineMark(item: item)
            if item.isContainer {
                Spacer()
                Image(systemName: "chevron.forward")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
        }
    }

    private var subtitle: String {
        item.isContainer
            ? formats.date(of: item)
            : formats.date(of: item) + " – " + formats.size(of: item)
    }
}
