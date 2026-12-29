import SwiftUI
import TreewiseCore
import TreewiseUI

/// The folder's toolbar where the width is compact, as on the iPhone, modelled on Files
/// (ADR 0132): the enclosing folder to go up to, one menu with the folder's commands, and
/// while selecting, Select All and Done above and the selection's commands below, and else
/// the row with Home, the search field and Go to Folder (ADR 0213).
struct CompactFolderToolbar: ToolbarContent {
    let window: BrowserWindow
    let browser: BrowserState
    let settings: BrowserSettings
    let undo: SharedUndo
    let actions: ItemActions
    /// The items the folder shows, which Select All selects.
    let items: [FileItem]
    @Binding var isSelecting: Bool

    private var tab: TabModel.ID { browser.layout.focusedPane.activeTabID }
    private var selection: Set<FileItem.ID> { browser.content(of: tab).selection }
    private var selected: [FileItem] { items.filter { selection.contains($0.id) } }
    private var isAllSelected: Bool { !items.isEmpty && selected.count == items.count }

    var body: some ToolbarContent {
        if isSelecting {
            ToolbarItem(placement: .topBarLeading) {
                Button(isAllSelected ? "Deselect All" : "Select All") {
                    browser.setSelection(isAllSelected ? [] : Set(items.map(\.id)), in: tab)
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("Done") { isSelecting = false }
                    .fontWeight(.semibold)
            }
            ToolbarItemGroup(placement: .bottomBar) { selectionBar }
        } else {
            ToolbarItem(placement: .topBarLeading) {
                EnclosingFolderButton(browser: browser)
            }
            ToolbarItem(placement: .topBarTrailing) { moreMenu }
            FolderRow(window: window, browser: browser, actions: actions)
        }
    }

    /// Cut, Copy and Move to Trash for the selection, and the rest of its commands.
    @ViewBuilder private var selectionBar: some View {
        let movable = !selected.isEmpty && selected.allSatisfy(\.isMovable)
        Button {
            actions.cut(selected)
        } label: {
            Label("Cut", systemImage: "scissors")
        }
        .disabled(!movable)
        Button {
            actions.copy(selected)
        } label: {
            Label("Copy", systemImage: "doc.on.doc")
        }
        .disabled(!movable)
        Spacer()
        Button(role: .destructive) {
            actions.moveToTrash(selected)
        } label: {
            Label("Move to Trash", systemImage: "trash")
        }
        .disabled(selected.isEmpty || !selected.allSatisfy(\.canBeRenamedOrTrashed))
        SelectionActionsMenu(selected: selected, actions: actions)
    }

    /// The folder's one menu: Home and Go to Folder…, Select, New Folder, Paste and Suggest Names for the whole
    /// folder, Undo and Redo, and the View menu's sorting and showing.
    private var moreMenu: some View {
        Menu {
            Section {
                Button(action: window.goHome) {
                    Label("Home", systemImage: "house")
                }
                Button {
                    window.goToFolder()
                } label: {
                    GoToFolderLabel(title: "Go to Folder…")
                }
            }
            Section {
                Button {
                    isSelecting = true
                } label: {
                    Label("Select", systemImage: "checkmark.circle")
                }
                .disabled(items.isEmpty)
                Button(action: actions.newFolder) {
                    Label("New Folder", systemImage: "folder.badge.plus")
                }
                .disabled(!actions.canAddItems)
                Button(action: actions.paste) {
                    Label("Paste", systemImage: "doc.on.clipboard")
                }
                .disabled(!actions.canPaste)
                WholeFolderNamesButton(actions: actions)
            }
            Section {
                Button(action: undo.undo) {
                    Label(undo.undoTitle, systemImage: "arrow.uturn.backward")
                }
                .disabled(!undo.canUndo)
                Button(action: undo.redo) {
                    Label(undo.redoTitle, systemImage: "arrow.uturn.forward")
                }
                .disabled(!undo.canRedo)
            }
            Section {
                ViewMenuItems(browser: browser, settings: settings)
            }
        } label: {
            Label("More", systemImage: "ellipsis.circle")
        }
        // The UI tests find it by it.
        .accessibilityIdentifier("moreMenu")
    }
}
