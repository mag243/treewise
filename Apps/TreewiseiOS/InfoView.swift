import SwiftUI
import TreewiseCore
import TreewiseUI

/// The items Info was asked for.
struct InfoRequest: Identifiable {
    let id = UUID()
    let items: [FileItem]
}

/// Info (ADR 0210): an item's kind, size, date and place, and for a folder its name pattern
/// with where that comes from and the template it follows, each beside the mark it gives the
/// folder; for several items how many there are and their total size.
struct InfoView: View {
    /// The room between the mark's folder and the text beside it.
    private static let markSpacing: CGFloat = 12

    let items: [FileItem]
    /// The place of a folder as the path bar says it: from its location down.
    let place: (FileItem.ID) -> String
    /// Closes Info where it is a sheet; `nil` in a popover, which a tap beside it closes.
    let done: (() -> Void)?
    /// Told how high the list is, for a popover as high as what it shows.
    let heightChanged: (CGFloat) -> Void

    private var details: ItemDetails {
        ItemDetails(
            items, calendar: .autoupdatingCurrent, locale: .autoupdatingCurrent,
            timeZone: .autoupdatingCurrent, now: .now, place: place)
    }

    /// The folder Info is about, when it is about one.
    private var folder: FileItem? {
        items.count == 1 ? items.first { $0.kind == .folder } : nil
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach(details.rows, id: \.label) { row in
                        LabeledContent(row.label, value: row.value)
                    }
                }
                if let folder { kept(for: folder) }
            }
            .onScrollGeometryChange(for: CGFloat.self) { geometry in
                geometry.contentSize.height + geometry.contentInsets.top
                    + geometry.contentInsets.bottom
            } action: { _, height in
                heightChanged(height)
            }
            .navigationTitle(Text(verbatim: details.title))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if let done {
                    ToolbarItem(placement: .confirmationAction) { Button("Done", action: done) }
                }
            }
        }
        .task { NameServices.folderPatterns.look(at: folder.map { [$0.id] } ?? []) }
    }

    @ViewBuilder private func kept(for folder: FileItem) -> some View {
        if let template = NameServices.folderPatterns.followed[folder.id] {
            Section("Follows template") {
                HStack(spacing: Self.markSpacing) {
                    FileIcon(item: folder, mark: .template)
                    Text(verbatim: template)
                }
            }
        }
        if let pattern = NameServices.folderPatterns.shown[folder.id] {
            Section("Name pattern") {
                HStack(spacing: Self.markSpacing) {
                    FileIcon(item: folder, mark: .pattern)
                    VStack(alignment: .leading) {
                        Text(
                            NameMarkColors.text(
                                pattern.text, marks: NameMark.inPattern(pattern.text)))
                        Group {
                            if let template = pattern.templateName {
                                Text("from template “\(template)”")
                            } else {
                                Text("own pattern")
                            }
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }
}
