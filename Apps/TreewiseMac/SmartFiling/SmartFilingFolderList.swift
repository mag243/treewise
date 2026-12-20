import AppKit
import TreewiseCore

/// A list of folders in Settings' Smart Filing tab, in the look of the Names tab's list: the
/// folder's icon and name with a line of small grey text below, and + and − under it.
@MainActor
final class SmartFilingFolderList: NSObject, NSTableViewDataSource, NSTableViewDelegate {
    /// One folder in the list.
    struct Row: Equatable {
        let id: String
        let path: String
        let detail: String
        let isProblem: Bool
    }

    private static let spacing: CGFloat = 8
    private static let rowHeight: CGFloat = 40
    private static let iconSize: CGFloat = 24
    private static let textSpacing: CGFloat = 1

    var onAdd: () -> Void = {}
    var onRemove: () -> Void = {}
    var onOpen: () -> Void = {}
    var onSelect: () -> Void = {}

    private let table = NSTableView()
    private var rows: [Row] = []
    private var contextMenu: SettingsListMenu?
    private let addTitle: String
    private lazy var remove = ActionButton(
        title: String(localized: "Remove Folder"), symbol: "minus"
    ) { [weak self] in self?.onRemove() }

    init(identifier: String, add: String) {
        addTitle = add
        super.init()
        table.setAccessibilityIdentifier(identifier)
    }

    /// The id of the folder selected.
    var selection: String? {
        rows.indices.contains(table.selectedRow) ? rows[table.selectedRow].id : nil
    }

    /// The list with its heading, its buttons and the note below them.
    func section(_ title: String, height: CGFloat, buttons: [NSButton], note: String) -> NSView {
        table.addTableColumn(NSTableColumn(identifier: .init("folder")))
        table.rowHeight = Self.rowHeight
        table.dataSource = self
        table.delegate = self
        table.target = self
        table.doubleAction = #selector(open)
        table.setAccessibilityLabel(title)
        contextMenu = SettingsListMenu(for: table) { [weak self] _ in
            [
                ClosureMenuItem(String(localized: "Change…"), symbol: "slider.horizontal.3") {
                    self?.onOpen()
                },
                ClosureMenuItem(String(localized: "Remove"), symbol: "minus") {
                    self?.onRemove()
                },
            ]
        }
        let add = ActionButton(title: addTitle, symbol: "plus") { [weak self] in self?.onAdd() }
        let row = NSStackView()
        row.setViews([add, remove], in: .leading)
        row.setViews(buttons, in: .trailing)
        row.widthAnchor.constraint(equalToConstant: SettingsList.width).isActive = true
        let stack = NSStackView(views: [
            SettingsList.heading(title), SettingsList.scroll(table, height: height), row,
            SettingsList.note(note),
        ])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = Self.spacing
        return stack
    }

    /// Shows `rows`, keeping the folder selected.
    func show(_ rows: [Row]) {
        guard rows != self.rows else { return }
        let selected = selection
        let isSameList = rows.map(\.id) == self.rows.map(\.id)
        self.rows = rows
        if isSameList {
            // Reading changes a line many times; the list keeps its selection and position.
            table.reloadData(forRowIndexes: IndexSet(rows.indices), columnIndexes: [0])
        } else {
            table.reloadData()
            let index = rows.firstIndex { $0.id == selected } ?? 0
            if !rows.isEmpty { table.selectRowIndexes([index], byExtendingSelection: false) }
        }
        remove.isEnabled = selection != nil
    }

    @objc private func open() {
        if table.clickedRow >= 0 { onOpen() }
    }

    func numberOfRows(in tableView: NSTableView) -> Int { rows.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int)
        -> NSView?
    {
        let shown = rows[row]
        let icon = NSImageView(image: NSWorkspace.shared.icon(for: .folder))
        icon.setAccessibilityElement(false)
        icon.widthAnchor.constraint(equalToConstant: Self.iconSize).isActive = true
        icon.heightAnchor.constraint(equalToConstant: Self.iconSize).isActive = true
        let name = NSTextField(labelWithString: (shown.path as NSString).lastPathComponent)
        let detail = NSTextField(labelWithString: shown.detail)
        detail.font = .preferredFont(forTextStyle: .caption1)
        detail.textColor = shown.isProblem ? Tint.problem : .secondaryLabelColor
        for label in [name, detail] {
            label.lineBreakMode = .byTruncatingTail
            label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        }
        detail.toolTip = shown.detail
        let texts = NSStackView(views: [name, detail])
        texts.orientation = .vertical
        texts.alignment = .leading
        texts.spacing = Self.textSpacing
        let cell = NSStackView(views: [icon, texts])
        cell.spacing = Self.spacing
        cell.toolTip = shown.path
        return cell
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        remove.isEnabled = selection != nil
        onSelect()
    }
}
