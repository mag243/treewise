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

    /// Paste, named after what it puts here (ADR 0132). A compact width has no room for that
    /// name beside the other buttons, so it says only Paste there, and VoiceOver the whole.
    private func paste(_ clipboard: ClipboardModel) -> some View {
        Button(action: actions.paste) {
            if window.isCompact {
                Text("Paste")
            } else {
                Text(Self.pasteTitle(clipboard, shortened: true))
            }
        }
        .accessibilityLabel(Self.pasteTitle(clipboard))
        .fontWeight(.semibold)
        .disabled(!actions.canPaste)
        // The UI tests find it by it.
        .accessibilityIdentifier("pasteBar")
    }

    /// Paste “Notes.md” for one item, Paste 3 Items for more.
    private static func pasteTitle(_ clipboard: ClipboardModel, shortened: Bool = false) -> String {
        if let item = clipboard.items.first, clipboard.items.count == 1 {
            let name = shortened ? ShortName.text(item.name) : item.name
            return String(localized: "Paste “\(name)”")
        }
        return String(localized: "Paste \(clipboard.items.count) Items")
    }
}
