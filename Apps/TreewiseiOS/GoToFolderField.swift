import SwiftUI
import TreewiseUI

/// Go to Folder's field: a text field with the look of a search field and the folder with an
/// arrow in it, as the magnifier is Search's alone (ADR 0213). ↑ and ↓ mark a folder and
/// Return opens it.
struct GoToFolderField: View {
    private static let spacing: CGFloat = 6
    private static let padding: CGFloat = 8
    private static let cornerRadius: CGFloat = 10

    @Binding var text: String
    /// Whether it has the keyboard.
    @Binding var isInUse: Bool
    /// Moves the mark in the list by so many rows.
    let moveMark: (Int) -> Void
    /// Opens the marked folder.
    let open: () -> Void
    let cancel: () -> Void

    var body: some View {
        HStack(spacing: Self.spacing) {
            GoToFolderSymbol.image
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            GoToFolderTextField(
                text: $text, isInUse: $isInUse, moveMark: moveMark, open: open, cancel: cancel)
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Label("Clear", systemImage: "xmark.circle.fill").labelStyle(.iconOnly)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
            }
        }
        .padding(Self.padding)
        .background(
            Color(uiColor: .tertiarySystemFill),
            in: RoundedRectangle(cornerRadius: Self.cornerRadius))
    }
}
