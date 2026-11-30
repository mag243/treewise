import AppKit
import TreewiseCore

/// The list of keywords under a field's brace (ADR 0156): a borderless panel that never takes
/// the key focus, so the field keeps typing, in the look of a menu; each row the keyword in
/// the field's colours, what it is and what it gives today.
@MainActor
final class KeywordCompletionPanel: NSPanel, NSTableViewDataSource, NSTableViewDelegate {
    private static let width: CGFloat = 430
    private static let rowHeight: CGFloat = 20
    private static let mostRows = 9
    private static let inset: CGFloat = 4
    private static let gap: CGFloat = 2
    private static let corner: CGFloat = 8
    private static let tokenWidth: CGFloat = 130
    private static let exampleWidth: CGFloat = 90

    private let table = NSTableView()
    private var rows: [KeywordCompletion.Row] = []
    private let marks: @MainActor (String) -> [ColoredRange]
    /// Called with a row clicked.
    var onPick: (Int) -> Void = { _ in }

    init(marks: @escaping @MainActor (String) -> [ColoredRange]) {
        self.marks = marks
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: Self.width, height: Self.rowHeight),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        isFloatingPanel = true
        hasShadow = true
        backgroundColor = .clear
        isOpaque = false
        let back = NSVisualEffectView()
        back.material = .menu
        back.state = .active
        back.wantsLayer = true
        back.layer?.cornerRadius = Self.corner
        back.layer?.masksToBounds = true
        makeTable()
        let scroll = NSScrollView()
        scroll.documentView = table
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.scrollerStyle = .overlay
        scroll.translatesAutoresizingMaskIntoConstraints = false
        back.addSubview(scroll)
        NSLayoutConstraint.activate([
            scroll.leadingAnchor.constraint(equalTo: back.leadingAnchor, constant: Self.inset),
            scroll.trailingAnchor.constraint(equalTo: back.trailingAnchor, constant: -Self.inset),
            scroll.topAnchor.constraint(equalTo: back.topAnchor, constant: Self.inset),
            scroll.bottomAnchor.constraint(equalTo: back.bottomAnchor, constant: -Self.inset),
        ])
        contentView = back
    }

    /// The table of rows: the keyword, what it is, and what it gives, chosen by the keys
    /// the field passes on and never focused itself.
    private func makeTable() {
        for (id, width) in [
            ("token", Self.tokenWidth), ("what", 0), ("example", Self.exampleWidth),
        ] {
            let column = NSTableColumn(identifier: .init(id))
            // The keyword and the example keep their widths; what it is takes the rest.
            if width > 0 {
                column.width = width
                column.resizingMask = []
            } else {
                column.resizingMask = .autoresizingMask
            }
            table.addTableColumn(column)
        }
        table.headerView = nil
        table.rowHeight = Self.rowHeight
        table.intercellSpacing = NSSize(width: Self.inset, height: 0)
        table.backgroundColor = .clear
        table.style = .plain
        table.refusesFirstResponder = true
        table.dataSource = self
        table.delegate = self
        table.target = self
        table.action = #selector(clicked)
        table.columnAutoresizingStyle = .uniformColumnAutoresizingStyle
        table.setAccessibilityLabel(String(localized: "Keywords"))
    }

    /// The row chosen.
    var chosen: Int { table.selectedRow }

    /// Shows `rows` under the point `below`, in screen coordinates, with the first chosen.
    func show(_ rows: [KeywordCompletion.Row], below point: NSPoint, on parent: NSWindow) {
        self.rows = rows
        table.reloadData()
        // A scroller only for rows that do not fit.
        table.enclosingScrollView?.hasVerticalScroller = rows.count > Self.mostRows
        choose(0)
        let height =
            CGFloat(min(rows.count, Self.mostRows)) * Self.rowHeight + 2 * Self.inset
        // Under the brace, but within the window's sides, so nothing beside it is covered.
        let window = parent.frame
        let left = max(window.minX, min(point.x, window.maxX - Self.width))
        setFrame(
            NSRect(x: left, y: point.y - height - Self.gap, width: Self.width, height: height),
            display: true)
        if self.parent == nil { parent.addChildWindow(self, ordered: .above) }
        orderFront(nil)
    }

    /// Closes the list.
    func hide() {
        parent?.removeChildWindow(self)
        orderOut(nil)
    }

    /// Chooses the row `by` rows on, round the list.
    func move(by step: Int) {
        guard !rows.isEmpty else { return }
        choose((max(chosen, 0) + step + rows.count) % rows.count)
    }

    private func choose(_ row: Int) {
        table.selectRowIndexes([row], byExtendingSelection: false)
        table.scrollRowToVisible(row)
        let said = rows.indices.contains(row) ? rows[row].shown : ""
        NSAccessibility.post(
            element: table, notification: .announcementRequested,
            userInfo: [.announcement: said, .priority: NSAccessibilityPriorityLevel.high.rawValue])
    }

    @objc private func clicked() {
        if table.clickedRow >= 0 { onPick(table.clickedRow) }
    }

    // MARK: - NSTableViewDataSource and NSTableViewDelegate

    func numberOfRows(in tableView: NSTableView) -> Int { rows.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int)
        -> NSView?
    {
        let shown = rows[row]
        let field: NSTextField
        switch tableColumn?.identifier.rawValue {
        case "token":
            field = NSTextField(labelWithAttributedString: token(of: shown))
        case "what":
            field = NSTextField(labelWithString: Self.what(of: shown))
            field.textColor = .secondaryLabelColor
        default:
            field = NSTextField(labelWithString: Self.example(of: shown) ?? "")
            field.textColor = .tertiaryLabelColor
            field.alignment = .right
        }
        field.lineBreakMode = .byTruncatingTail
        return field
    }

    /// The row's keyword in the colour the field gives that keyword as it is, so a row to
    /// choose a format, `{date:…}`, is not marked as a problem.
    private func token(of row: KeywordCompletion.Row) -> NSAttributedString {
        let font = NSFont.monospacedSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .regular)
        let token = NSMutableAttributedString(string: row.shown, attributes: [.font: font])
        if let color = marks(Self.plain(of: row)).first?.color {
            token.addAttribute(
                .backgroundColor, value: color, range: NSRange(location: 0, length: token.length))
        }
        return token
    }

    private static func plain(of row: KeywordCompletion.Row) -> String {
        switch row {
        case .keyword(let keyword), .choosingFormat(let keyword), .format(let keyword, _):
            "{\(keyword.name)}"
        }
    }

    private static func what(of row: KeywordCompletion.Row) -> String {
        switch row {
        case .keyword(let keyword): keyword.what
        case .choosingFormat: String(localized: "Choose a Format")
        case .format(_, let format): format.what
        }
    }

    private static func example(of row: KeywordCompletion.Row) -> String? {
        switch row {
        case .keyword(let keyword): keyword.example
        case .choosingFormat: nil
        case .format(_, let format): format.example
        }
    }
}
