import SwiftUI
import TreewiseCore
import TreewiseUI

/// The row at the bottom of a folder where no sidebar stands beside it (ADR 0213): Home, the
/// search field and Go to Folder, and while items are cut or copied Paste and Empty Clipboard,
/// with the search field shrunk to its symbol. On iOS 18 the search field stays at the top.
struct FolderRow: ToolbarContent {
    let window: BrowserWindow
    let browser: BrowserState
    let actions: ItemActions

    var body: some ToolbarContent {
        if #available(iOS 26.0, *) {
            ToolbarItem(placement: .bottomBar) { home }
            ToolbarSpacer(.flexible, placement: .bottomBar)
            DefaultToolbarItem(kind: .search, placement: .bottomBar)
            ToolbarSpacer(.flexible, placement: .bottomBar)
            ToolbarItem(placement: .bottomBar) { goToFolder }
            if let clipboard = browser.clipboard {
                ToolbarSpacer(.flexible, placement: .bottomBar)
                ToolbarItem(placement: .bottomBar) { paste(clipboard) }
                ToolbarSpacer(.fixed, placement: .bottomBar)
                ToolbarItem(placement: .bottomBar) { emptyClipboard }
            }
        } else {
            ToolbarItemGroup(placement: .bottomBar) {
                home
                Spacer()
                if let clipboard = browser.clipboard {
                    goToFolder
                    Spacer()
                    paste(clipboard)
                    Spacer()
                    emptyClipboard
                } else {
                    goToFolder
                }
            }
        }
    }

    private var home: some View {
        Button(action: window.goHome) {
            Label("Home", systemImage: "house")
        }
        // The UI tests find it by it.
        .accessibilityIdentifier("home")
    }

    private var goToFolder: some View {
        Button {
            window.goToFolder()
        } label: {
            GoToFolderLabel()
        }
        // The UI tests find it by it.
        .accessibilityIdentifier("goToFolder")
    }

    private var emptyClipboard: some View {
        Button(role: .cancel, action: browser.emptyClipboard) {
            Label("Empty Clipboard", systemImage: "xmark.circle")
        }
        // The UI tests find it by it.
        .accessibilityIdentifier("emptyClipboard")
    }

    /// Paste, named after what it puts here (ADR 0132). Beside the search field's symbol a
    /// narrow row has no room for that name and would put Paste away in a menu, so it says
    /// only Paste there, and VoiceOver the whole.
    private func paste(_ clipboard: ClipboardModel) -> some View {
        Button(action: actions.paste) {
            if isNarrow { Text("Paste") } else { Text(Self.pasteTitle(clipboard)) }
        }
        .accessibilityLabel(Self.pasteTitle(clipboard))
        .fontWeight(.semibold)
        .disabled(!actions.canPaste)
        // The UI tests find it by it.
        .accessibilityIdentifier("pasteBar")
    }

    /// Whether the search field stands in the row too, in a compact width.
    private var isNarrow: Bool {
        if #available(iOS 26.0, *) { window.isCompact } else { false }
    }

    /// Paste “Notes.md” for one item, Paste 3 Items for more.
    private static func pasteTitle(_ clipboard: ClipboardModel) -> String {
        if let item = clipboard.items.first, clipboard.items.count == 1 {
            return String(localized: "Paste “\(item.name)”")
        }
        return String(localized: "Paste \(clipboard.items.count) Items")
    }
}
