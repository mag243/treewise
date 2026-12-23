import AppKit
import TreewiseCore
import TreewiseUI

/// The overview of several files to file, grouped by the folder each goes to (ADR 0188):
/// first those of one of three folders, then each folder with its files and their new names,
/// last what Treewise does not know. One Undo takes all of it back.
@MainActor
enum SmartFilingReviewSheet {
    /// Shows the files of `shown` on `window`.
    ///
    /// The sheet changes a copy, so Cancel leaves what the bar shows as it was.
    static func present(_ shown: SmartFilingReviewModel, browser: BrowserState, on window: NSWindow)
    {
        let files = shown.copy()
        let sheet = SmartFilingReviewController(model: files)
        let sheetWindow = NSWindow(contentViewController: sheet)
        sheet.finish = { [weak window, weak sheetWindow] isFiled in
            guard let window, let sheetWindow else { return }
            window.endSheet(sheetWindow)
            let moves = files.moves
            guard isFiled, !moves.isEmpty else { return }
            Task { await SmartFilingService.shared.file(moves, in: browser) }
        }
        window.beginSheet(sheetWindow)
    }
}

/// The sheet's view: the groups in a list that scrolls, and the buttons.
@MainActor
final class SmartFilingReviewController: NSViewController {
    private static let width = SheetLayout.wideWidth
    private static let listHeight: CGFloat = 340
    private static var innerWidth: CGFloat { width - 2 * SheetLayout.margin }

    let model: SmartFilingReviewModel
    /// Called with whether to file the files.
    var finish: (Bool) -> Void = { _ in }

    private let table = NSTableView()
    private var rows: [SmartFilingReviewRow] = []
    /// A file sent to another folder, kept in view once the list shows it there.
    private var followed: FileItem.ID?
    private lazy var file = ClosureButton(title: "") { [weak self] in
        guard let self else { return }
        // A name being typed counts.
        view.window?.makeFirstResponder(nil)
        finish(true)
    }

    init(model: SmartFilingReviewModel) {
        self.model = model
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override func loadView() {
        let title = SheetLayout.title(String(localized: "File \(model.entries.count) Files"))
        let note = SettingsList.note(
            String(
                localized:
                    "Each file goes to the folder Treewise suggests for it, under the name by that folder’s pattern. Change a folder or a name, or leave a file out."
            ), width: Self.innerWidth)
        table.addTableColumn(NSTableColumn(identifier: .init("file")))
        table.selectionHighlightStyle = .none
        table.usesAutomaticRowHeights = true
        table.dataSource = self
        table.delegate = self
        table.setAccessibilityLabel(String(localized: "Files and their folders"))
        table.setAccessibilityIdentifier("smartFilingReview")
        let scroll = SettingsList.scroll(
            table, width: Self.innerWidth, height: Self.listHeight)
        let buttons = buttons()
        let stack = SheetLayout.column([title, note, scroll, buttons])
        stack.widthAnchor.constraint(equalToConstant: Self.width).isActive = true
        buttons.widthAnchor.constraint(equalToConstant: Self.innerWidth).isActive = true
        view = stack
        Observing.follow(self) { $0.update() }
    }

    private func buttons() -> NSView {
        let all = ClosureButton(title: String(localized: "All to One Folder…")) { [weak self] in
            guard let self, let window = view.window else { return }
            SmartFilingMenu.askForFolder(on: window) { [weak self] folder in
                guard let self else { return }
                choose(folder, for: model.entries.map(\.id))
            }
        }
        let cancel = ClosureButton(title: String(localized: "Cancel")) { [weak self] in
            self?.finish(false)
        }
        file.setAccessibilityIdentifier("smartFilingReviewFile")
        return SheetLayout.buttonRow(leading: [all], cancel: cancel, confirm: file)
    }

    private func update() {
        let count = model.filed.count
        file.title = String(localized: "File \(count) Files")
        file.isEnabled = count > 0
        let found = SmartFilingReviewRow.rows(of: model)
        guard found != rows else { return }
        // A row that only changed is replaced alone, so the list keeps its position.
        let isSameList = found.map(\.identity) == rows.map(\.identity)
        let changed = IndexSet(
            isSameList ? found.indices.filter { found[$0] != rows[$0] } : [])
        rows = found
        if isSameList {
            // Not reloadData(forRowIndexes:): with automatic row heights AppKit gives a view
            // it makes that way its smallest width, and leaves the row its old height.
            table.beginUpdates()
            table.removeRows(at: changed, withAnimation: [])
            table.insertRows(at: changed, withAnimation: [])
            table.endUpdates()
        } else {
            table.reloadData()
        }
        showFollowed()
    }

    /// Scrolls the file sent to another folder into view in its new group.
    private func showFollowed() {
        guard let followed,
            let index = rows.firstIndex(where: { $0.identity == .file(followed) })
        else { return }
        self.followed = nil
        table.scrollRowToVisible(index)
    }

    // MARK: - What the rows do

    /// Shows the menu with other folders for the files of a group, below `button`.
    /// With `following`, the file is kept in view in the group it goes to.
    func chooseOther(
        for entries: [SmartFilingReviewModel.Entry], under button: NSView, following: Bool = false
    ) {
        guard let first = entries.first else { return }
        let ids = entries.map(\.id)
        let followed = following ? first.id : nil
        SmartFilingMenu.offer(for: first, under: button) { [weak self] destination in
            self?.choose(destination, for: ids, following: followed)
        }
    }

    private func choose(
        _ destination: SmartFilingDestination, for ids: [FileItem.ID],
        following followed: FileItem.ID? = nil
    ) {
        self.followed = followed
        Task { await model.choose(destination, for: ids) }
    }
}

extension SmartFilingReviewController: NSTableViewDataSource, NSTableViewDelegate {
    func numberOfRows(in tableView: NSTableView) -> Int { rows.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int)
        -> NSView?
    {
        rows.indices.contains(row) ? rows[row].makeView(for: self) : nil
    }

    func tableView(_ tableView: NSTableView, shouldSelectRow row: Int) -> Bool { false }
}
