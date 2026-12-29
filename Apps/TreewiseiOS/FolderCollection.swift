import SwiftUI
import TreewiseCore
import TreewiseUI
import UIKit
import UniformTypeIdentifiers

/// The table's rows as a UIKit collection view (ADR 0116): a tap opens a folder or shows a
/// file in Quick Look, a long press shows the context menu, a row is dragged as its item,
/// and a drop on a folder's row, or on a file's row or beside the rows for the folder shown,
/// goes through the drag rules (ADR 0047).
struct FolderCollection: UIViewRepresentable {
    let browser: BrowserState
    /// The app's one undo history, which the system's Undo, ⌘Z and the three-finger swipe
    /// use while the table is the first responder (ADR 0047).
    let undoManager: UndoManager
    /// Whether the rows are a narrow folder's: the name with the date and size beneath it.
    let isNarrow: Bool
    /// The columns that fit, as the headings show them (ADR 0125).
    let layout: TableColumnLayout
    let items: [FileItem]
    let folder: FileItem?
    /// The folder opened, which may still be read while `folder` shows.
    let opened: FileItem.ID
    /// Whether the items are a search's results, from `folder` and below it (ADR 0202): each
    /// says its folder, and only a folder's own row takes a drop.
    let showsResults: Bool
    /// The item to bring into sight, once it is among the items.
    let revealRequest: FileItem.ID?
    let settings: BrowserSettings
    let actions: ItemActions
    let drops: ItemDrops
    /// What is kept for the folders shown that their icons have a mark for (ADR 0210).
    let marks: [FileItem.ID: FolderMark]
    /// Whether the user is selecting, when a tap selects instead of opening (ADR 0124).
    let isSelecting: Bool
    /// Starts selecting, as a two-finger swipe over the rows does.
    let beginSelecting: () -> Void
    /// Stops selecting, as Esc does (ADR 0135).
    let endSelecting: () -> Void
    /// Gives the search field the keyboard, as Find does (ADR 0135).
    let find: () -> Void
    /// Told when a touch in the list begins, which leaves the search bar.
    let touched: () -> Void
    /// Shows or hides the sidebar, as Show Sidebar does (ADR 0135).
    let toggleSidebar: () -> Void
    /// Whether the width is compact, where Info is a sheet.
    let isCompact: Bool
    /// The items Info was asked for, if any (ADR 0210).
    let info: InfoRequest?
    /// Told when the user closes Info.
    let closeInfo: () -> Void
    /// Whether the window shows a sheet or an alert, when the keyboard acts on nothing
    /// behind it (ADR 0135).
    let isPresenting: Bool

    func makeCoordinator() -> FolderCollectionCoordinator {
        FolderCollectionCoordinator()
    }

    func makeUIView(context: Context) -> UICollectionView {
        var list = UICollectionLayoutListConfiguration(appearance: .plain)
        list.showsSeparators = true
        let coordinator = context.coordinator
        list.trailingSwipeActionsConfigurationProvider = { [weak coordinator] path in
            coordinator?.trailingSwipe(at: path)
        }
        list.leadingSwipeActionsConfigurationProvider = { [weak coordinator] path in
            coordinator?.leadingSwipe(at: path)
        }
        let view = FolderCollectionView(
            frame: .zero,
            collectionViewLayout: UICollectionViewCompositionalLayout.list(using: list))
        view.sharedUndo = undoManager
        view.accessibilityIdentifier = "folderTable"
        context.coordinator.attach(to: view)
        return view
    }

    func updateUIView(_ view: UICollectionView, context: Context) {
        context.coordinator.update(with: self, in: view)
    }
}

/// Feeds the table's collection view and turns its events into `BrowserState`'s.
@MainActor
final class FolderCollectionCoordinator: NSObject, UICollectionViewDelegate {
    private(set) var content: FolderCollection?
    private var dataSource: UICollectionViewDiffableDataSource<Int, FileItem.ID>?
    private var itemsByID: [FileItem.ID: FileItem] = [:]
    /// The rows given last, in order, with the marks they show and what they all depend on.
    private var idsShown: [FileItem.ID]?
    private var marksShown: [FileItem.ID: FolderMark] = [:]
    private var rowsLook: RowsLook?
    /// Set while the view follows the state, so its own selection is not sent back.
    private var isApplyingState = false
    /// Where the arrow keys move the selection from (ADR 0135).
    var keyboard = KeyboardSelection()
    /// The selection and anchor of the pointer's last click (ADR 0136).
    var pointer = PointerSelection()
    /// The selection a rectangle dragged with the pointer started from.
    var bandStart: PointerSelection?
    private(set) weak var view: UICollectionView?
    /// The Info presented last, so it is presented once.
    var infoShown: InfoRequest.ID?

    func attach(to view: UICollectionView) {
        typealias Registration = UICollectionView.CellRegistration<
            UICollectionViewListCell, FileItem.ID
        >
        let registration = Registration { [weak self] cell, _, id in
            self?.configure(cell, for: id)
        }
        dataSource = UICollectionViewDiffableDataSource(collectionView: view) { view, path, id in
            view.dequeueConfiguredReusableCell(using: registration, for: path, item: id)
        }
        self.view = view
        (view as? FolderCollectionView)?.keys = self
        view.delegate = self
        view.dragDelegate = self
        view.dropDelegate = self
        view.dragInteractionEnabled = true
        view.allowsMultipleSelection = true
        view.allowsMultipleSelectionDuringEditing = true
        // The list's own keys move the selection (ADR 0135); the scroll view would take the
        // arrows, Space and ⌘↑ for scrolling first.
        view.allowsKeyboardScrolling = false
        view.selectionFollowsFocus = false
        attachPointer(to: view)
    }

    private func configure(_ cell: UICollectionViewListCell, for id: FileItem.ID) {
        guard let item = itemsByID[id] else { return }
        cell.accessories = [.multiselect(displayed: .whenEditing)]
        // The row under the pointer is highlighted (ADR 0136).
        cell.hoverStyle = UIHoverStyle(shape: .rect)
        let showsExtensions = content?.settings.showsExtensions ?? true
        let mark = content?.marks[id]
        let place = place(of: item)
        if content?.isNarrow == true {
            cell.contentConfiguration = UIHostingConfiguration {
                FolderNarrowRow(
                    item: item, showsExtensions: showsExtensions, mark: mark, place: place)
            }
        } else {
            cell.contentConfiguration = UIHostingConfiguration {
                FolderTableRow(
                    item: item, showsExtensions: showsExtensions, mark: mark,
                    layout: content?.layout ?? TableColumnLayout(), place: place)
            }
            .margins(.horizontal, FolderTableColumn.margin)
        }
    }

    func update(with content: FolderCollection, in view: UICollectionView) {
        let isFirst = self.content == nil
        // The list takes the keyboard when another folder is opened, as a tap in the sidebar
        // leaves it there, and as a sheet or an alert closes (ADR 0135). Not once the folder
        // is read: the user may be typing a search by then.
        let isAnotherFolder = self.content?.opened != content.opened
        let isUncovered = self.content?.isPresenting == true && !content.isPresenting
        if isAnotherFolder || isUncovered {
            DispatchQueue.main.async { view.becomeFirstResponder() }
        }
        self.content = content
        showRows(of: content, animated: !isFirst)
        if view.isEditing != content.isSelecting {
            isApplyingState = true
            view.isEditing = content.isSelecting
            isApplyingState = false
        }
        showSelection(of: content, in: view)
        reveal(for: content, in: view)
        if content.info != nil {
            // After this update, as UIKit presents nothing while SwiftUI changes its views.
            DispatchQueue.main.async { [weak self] in self?.showInfo(for: content, in: view) }
        }
    }

    /// Gives the list its rows, and draws those again that changed: an item may change under
    /// the same identity, as when it is renamed or its size changes. A search's results come
    /// by the thousand, so rows that stay as they are are left alone.
    private func showRows(of content: FolderCollection, animated: Bool) {
        let look = RowsLook(content)
        let isLookChanged = look != rowsLook
        rowsLook = look
        let before = itemsByID
        let marksBefore = marksShown
        itemsByID = Dictionary(content.items.map { ($0.id, $0) }) { first, _ in first }
        marksShown = content.marks
        let ids = content.items.map(\.id)
        let changed = ids.filter { id in
            guard let item = before[id] else { return false }
            return isLookChanged || item != itemsByID[id] || marksBefore[id] != marksShown[id]
        }
        guard !changed.isEmpty || ids != idsShown else { return }
        idsShown = ids
        var snapshot = NSDiffableDataSourceSnapshot<Int, FileItem.ID>()
        snapshot.appendSections([0])
        snapshot.appendItems(ids)
        snapshot.reconfigureItems(changed)
        dataSource?.apply(snapshot, animatingDifferences: animated && !content.showsResults)
    }

    private func showSelection(of content: FolderCollection, in view: UICollectionView) {
        let tab = content.browser.layout.focusedPane.activeTabID
        let selected = content.browser.content(of: tab).selection
        let selectedRows = Set(view.indexPathsForSelectedItems ?? [])
        guard !selected.isEmpty || !selectedRows.isEmpty else { return }
        isApplyingState = true
        defer { isApplyingState = false }
        for (index, item) in content.items.enumerated() {
            let path = IndexPath(item: index, section: 0)
            let isSelected = selectedRows.contains(path)
            if selected.contains(item.id), !isSelected {
                view.selectItem(at: path, animated: false, scrollPosition: [])
            } else if !selected.contains(item.id), isSelected {
                view.deselectItem(at: path, animated: false)
            }
        }
    }

    /// The item of a row.
    func item(at path: IndexPath?) -> FileItem? {
        guard let path, let id = dataSource?.itemIdentifier(for: path) else { return nil }
        return itemsByID[id]
    }

    // MARK: - Selection, open, menu

    func collectionView(_ view: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        selectionChanged(in: view)
    }

    func collectionView(_ view: UICollectionView, didDeselectItemAt indexPath: IndexPath) {
        selectionChanged(in: view)
    }

    private func selectionChanged(in view: UICollectionView) {
        guard !isApplyingState, let browser = content?.browser else { return }
        let ids = (view.indexPathsForSelectedItems ?? []).compactMap { item(at: $0)?.id }
        browser.setSelection(Set(ids), in: browser.layout.focusedPane.activeTabID)
    }

    /// While the user selects, a tap selects and opens nothing (ADR 0124).
    func collectionView(
        _ view: UICollectionView, canPerformPrimaryActionForItemAt indexPath: IndexPath
    ) -> Bool {
        // A click selects; a double click opens (ADR 0136).
        !view.isEditing && !isPointerTouch(in: view)
    }

    func collectionView(
        _ view: UICollectionView, shouldBeginMultipleSelectionInteractionAt indexPath: IndexPath
    ) -> Bool {
        true
    }

    func collectionView(
        _ view: UICollectionView, didBeginMultipleSelectionInteractionAt indexPath: IndexPath
    ) {
        content?.beginSelecting()
    }

    func collectionView(
        _ view: UICollectionView, performPrimaryActionForItemAt indexPath: IndexPath
    ) {
        guard let item = item(at: indexPath) else { return }
        content?.actions.open(item)
    }

    func collectionView(
        _ view: UICollectionView, contextMenuConfigurationForItemsAt indexPaths: [IndexPath],
        point: CGPoint
    ) -> UIContextMenuConfiguration? {
        guard let actions = content?.actions else { return nil }
        if indexPaths.count == 1, let row = item(at: indexPaths.first)?.id {
            rightClicked(row, in: view)
        }
        let items = indexPaths.compactMap { item(at: $0) }
        return UIContextMenuConfiguration(actionProvider: { _ in
            UIMenu(
                children: ItemCommands.sections(for: items, actions: actions).map { section in
                    UIMenu(options: .displayInline, children: section.map(Self.action))
                })
        })
    }

    private static func action(for command: ItemCommand) -> UIMenuElement {
        guard command.children.isEmpty else {
            return UIMenu(
                title: command.title, image: command.image,
                children: command.read.map { [reading($0)] } ?? command.children.map(action))
        }
        var attributes: UIMenuElement.Attributes = []
        if command.isDestructive { attributes.insert(.destructive) }
        if !command.isEnabled { attributes.insert(.disabled) }
        return UIAction(
            title: command.title, image: command.image,
            attributes: attributes, state: command.isOn ? .on : .off
        ) { _ in command.perform() }
    }

    /// Groups of commands that are read as their submenu opens.
    private static func reading(_ read: @escaping @MainActor () async -> [ItemCommand.Group])
        -> UIMenuElement
    {
        UIDeferredMenuElement.uncached { completion in
            Task { @MainActor in
                completion(
                    await read().map { group in
                        UIMenu(
                            title: group.title, options: .displayInline,
                            children: group.commands.map(action))
                    })
            }
        }
    }
}
