import SwiftUI
import TreewiseCore
import TreewiseUI

/// Below a search's results, for a folder that is somewhere else: goes on in Go to Folder
/// with what was typed (ADR 0213).
struct SearchGoesOn: View {
    private static let padding: CGFloat = 10

    let window: BrowserWindow
    let browser: BrowserState
    let tab: TabModel.ID

    var body: some View {
        let typed = browser.content(of: tab).query.trimmingCharacters(in: .whitespaces)
        if !typed.isEmpty {
            // The bar reaches behind the keyboard; around the button and not on it, or
            // VoiceOver would take the button to reach that far too.
            HStack {
                Button {
                    window.goToFolder(typed)
                } label: {
                    Label {
                        Text("Go to Folder “\(ShortName.text(typed))”…")
                    } icon: {
                        GoToFolderSymbol.image
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal)
                    .padding(.vertical, Self.padding)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .font(.subheadline)
                // The UI tests find it by it.
                .accessibilityIdentifier("searchGoesOn")
            }
            .background(.bar)
        }
    }
}
