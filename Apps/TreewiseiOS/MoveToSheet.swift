import SwiftUI
import TreewiseCore
import TreewiseUI

/// What Move to… or Copy to… is asked for: the items, and whether they move or copy.
struct MoveToRequest: Identifiable {
    enum Purpose {
        case move
        case copy
    }

    let id = UUID()
    let items: [FileItem]
    let purpose: Purpose
}

/// Move to… and Copy to…, at every width (ADR 0147, ADR 0180): the folders items were last
/// moved or copied into, the favorites and the locations as a tree in one sheet. A tap
/// chooses a folder, an arrow opens it in place, and Move or Copy lands the items in the
/// folder chosen, through the drag rules as a drop with ⌘ or ⌥ would.
struct MoveToSheet: View {
    let request: MoveToRequest
    let browser: BrowserState
    let drops: ItemDrops
    @Environment(\.dismiss) private var dismiss
    @State private var tree: MoveTargetTree?

    var body: some View {
        NavigationStack {
            List {
                if let tree {
                    ForEach(MoveTargetTree.Section.allCases, id: \.self) { section in
                        let rows = tree.rows(in: section)
                        if !rows.isEmpty {
                            Section(Self.title(of: section)) {
                                ForEach(rows) { row in
                                    MoveTargetRow(
                                        row: row, tree: tree, isRecent: section == .recent)
                                }
                            }
                        }
                    }
                }
            }
            .reportsSheetHeight()
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbar }
            .safeAreaInset(edge: .bottom) { foot }
            .task { await showTree() }
        }
        .sheetFitsContent()
    }

    private var title: String {
        switch request.purpose {
        case .move: String(localized: "Move to Folder")
        case .copy: String(localized: "Copy to Folder")
        }
    }

    private static func title(of section: MoveTargetTree.Section) -> String {
        switch section {
        case .recent: String(localized: "Recent")
        case .favorites: String(localized: "Favorites")
        case .locations: String(localized: "Locations")
        }
    }

    /// ⌘ for a move and ⌥ for a copy, as a drop forced to one.
    private var modifiers: DropModifiers { request.purpose == .move ? .command : .option }

    private func showTree() async {
        let tree = MoveTargetTree(
            subfolders: { await browser.subfolders(of: $0) },
            presence: { await browser.subfolderPresence(in: $0) },
            allows: { drops.allows(request.items, on: $0, modifiers: modifiers) },
            holds: { drops.holds(request.items, in: $0, modifiers: modifiers) })
        await tree.show(
            recent: await browser.recentTargets(), favorites: browser.favorites,
            locations: browser.locations)
        self.tree = tree
    }

    /// What Move or Copy will do, or how to choose.
    private var foot: some View {
        Text(footText)
            .font(.footnote)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal)
            .padding(.vertical, MoveTargetRow.spacing)
            .background(.bar)
            // The UI tests find it by it.
            .accessibilityIdentifier("moveToFoot")
    }

    private var footText: String {
        guard let target = tree?.chosen else {
            return String(localized: "Tap a folder to choose it.")
        }
        let count = request.items.count
        switch (request.purpose, request.items.first) {
        case (.move, let item?) where count == 1:
            return String(localized: "Move “\(item.name)” to “\(target.name)”")
        case (.copy, let item?) where count == 1:
            return String(localized: "Copy “\(item.name)” to “\(target.name)”")
        case (.move, _):
            return String(localized: "Move \(count) items to “\(target.name)”")
        case (.copy, _):
            return String(localized: "Copy \(count) items to “\(target.name)”")
        }
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button("Cancel") { dismiss() }
        }
        ToolbarItem(placement: .confirmationAction) {
            Button(request.purpose == .move ? "Move" : "Copy") {
                guard let target = tree?.chosen else { return }
                drops.land(request.items, on: target, modifiers: modifiers)
                dismiss()
            }
            .disabled(tree?.chosen == nil)
            // The UI tests find it by it.
            .accessibilityIdentifier("moveToConfirm")
        }
    }
}

/// A folder in Move to…: an arrow that opens it in place where it holds folders, and its
/// name, which a tap chooses as the target.
private struct MoveTargetRow: View {
    static let spacing: CGFloat = 8
    /// How far a folder stands in from the folder that holds it.
    private static let indent: CGFloat = 22
    private static let arrowSize: CGFloat = 28
    /// How much of a folder the items may not go into shows.
    private static let refusedOpacity = 0.4
    private static let chosenTint = 0.22

    let row: MoveTargetTree.Row
    let tree: MoveTargetTree
    let isRecent: Bool

    var body: some View {
        HStack(spacing: Self.spacing) {
            arrow
            Button {
                tree.choose(row)
            } label: {
                HStack(spacing: Self.spacing) {
                    Label(row.folder.name, systemImage: ItemSymbol.name(for: row.folder))
                    Spacer()
                    if tree.isChosen(row) {
                        Image(systemName: "checkmark").foregroundStyle(.tint).fontWeight(.semibold)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!row.isAllowed)
            .opacity(row.isAllowed ? 1 : Self.refusedOpacity)
            .accessibilityAddTraits(tree.isChosen(row) ? .isSelected : [])
            // The UI tests find a recent target by it.
            .accessibilityIdentifier(isRecent ? "recent-\(row.folder.name)" : row.folder.name)
            // Beside the greyed folder and not in it, so the reason reads at full strength.
            if row.holdsItems {
                Text("Already here").font(.footnote).foregroundStyle(.secondary)
            }
        }
        .padding(.leading, CGFloat(row.depth) * Self.indent)
        .listRowBackground(tree.isChosen(row) ? Color.accentColor.opacity(Self.chosenTint) : nil)
    }

    /// The arrow, which keeps its place where a folder holds no folders, so names align.
    private var arrow: some View {
        Button {
            Task { await tree.toggle(row) }
        } label: {
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .rotationEffect(.degrees(row.isOpen ? 90 : 0))
                .frame(width: Self.arrowSize, height: Self.arrowSize)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .foregroundStyle(.secondary)
        .opacity(row.hasArrow ? 1 : 0)
        .disabled(!row.hasArrow)
        .accessibilityHidden(!row.hasArrow)
        .accessibilityLabel(
            row.isOpen
                ? String(localized: "Close \(row.folder.name)")
                : String(localized: "Open \(row.folder.name)")
        )
        // The UI tests find it by it.
        .accessibilityIdentifier("moveToOpen-\(row.folder.name)")
    }
}
