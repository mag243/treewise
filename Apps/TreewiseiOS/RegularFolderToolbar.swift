import SwiftUI
import TreewiseCore
import TreewiseUI

/// The folder's toolbar at the iPad's full width: Back, Forward, Enclosing Folder and Undo,
/// and Paste, New Folder, the View menu and Select, or while selecting the selection's
/// buttons (ADR 0124, ADR 0125).
struct RegularFolderToolbar: ToolbarContent {
    let window: BrowserWindow
    let browser: BrowserState
    let settings: BrowserSettings
    let undo: SharedUndo
    let actions: ItemActions
    /// The items the folder shows, which Select All selects.
    let items: [FileItem]
    @Binding var isSelecting: Bool

    private var tab: TabModel { browser.layout.focusedPane.activeTab }

    var body: some ToolbarContent {
        if !window.showsSidebar, !isSelecting {
            FolderRow(window: window, browser: browser, actions: actions)
        }
        ToolbarItemGroup(placement: .topBarLeading) {
            Button {
                Task { await browser.goBack(pane: 0) }
            } label: {
                Label("Back", systemImage: "chevron.backward")
            }
            .disabled(!tab.history.canGoBack)
            Button {
                Task { await browser.goForward(pane: 0) }
            } label: {
                Label("Forward", systemImage: "chevron.forward")
            }
            .disabled(!tab.history.canGoForward)
            Button {
                Task { await browser.goUp(pane: 0) }
            } label: {
                Label("Enclosing Folder", systemImage: "arrow.up")
            }
            .disabled(!browser.canGoUp(pane: 0))
            // A tap undoes; a long press offers Redo, as in Pages (ADR 0125).
            Menu {
                Button(action: undo.redo) {
                    Label(undo.redoTitle, systemImage: "arrow.uturn.forward")
                }
                .disabled(!undo.canRedo)
            } label: {
                Label(undo.undoTitle, systemImage: "arrow.uturn.backward")
            } primaryAction: {
                undo.undo()
            }
            .disabled(!undo.canUndo && !undo.canRedo)
            // The UI tests find it by it.
            .accessibilityIdentifier("undo")
        }
        ToolbarItemGroup(placement: .topBarTrailing) {
            if isSelecting {
                SelectionButtons(
                    browser: browser, actions: actions, items: items, isSelecting: $isSelecting)
            } else {
                Button(action: actions.paste) {
                    Label("Paste", systemImage: "doc.on.clipboard")
                }
                .disabled(!actions.canPaste)
                Button(action: actions.newFolder) {
                    Label("New Folder", systemImage: "folder.badge.plus")
                }
                .disabled(!actions.canAddItems)
                ViewMenu(browser: browser, settings: settings, actions: actions)
                Button("Select") { isSelecting = true }
                    .disabled(items.isEmpty)
            }
        }
    }
}
