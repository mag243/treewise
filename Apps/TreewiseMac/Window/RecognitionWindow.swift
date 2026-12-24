import AppKit
import TreewiseCore
import TreewiseUI
import UniformTypeIdentifiers

/// The Recognition list's editor in a window of its own, as Mail's rules (ADR 0159): the
/// fields, kinds and sender names in a source list on the left, the user's words for the
/// one chosen on the right, and Export…, Import… and Done under those.
@MainActor
final class RecognitionWindow: NSWindowController, NSWindowDelegate, NSTableViewDataSource,
    NSTableViewDelegate
{
    private static let size = NSSize(width: 640, height: 440)
    private static let sourceWidth: CGFloat = 190
    private static let margin: CGFloat = 12
    /// The room beside a row's text in the source list.
    private static let cellInset: CGFloat = 2
    private static var shown: RecognitionWindow?

    private enum Row {
        case group(String)
        case section(RecognitionListModel.Section)
    }

    private let model: RecognitionListModel
    private let rows: [Row] = RecognitionListModel.groups.flatMap { group in
        [Row.group(String(localized: group.title))] + group.sections.map(Row.section)
    }
    private let source = NSTableView()
    private let words: RecognitionWordsPane

    /// Shows the editor, bringing an open one to the front.
    static func show(model: RecognitionListModel) {
        let window = shown ?? RecognitionWindow(model: model)
        shown = window
        window.showWindow(nil)
        window.window?.makeKeyAndOrderFront(nil)
    }

    private init(model: RecognitionListModel) {
        self.model = model
        words = RecognitionWordsPane(model: model)
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: Self.size),
            styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: true)
        window.title = String(localized: "Recognition")
        window.minSize = Self.size
        window.isRestorable = false
        window.tabbingMode = .disallowed
        super.init(window: window)
        window.delegate = self
        window.contentView = content()
        window.center()
        select(model.selected)
        Observing.follow(self) { $0.reloadSource() }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    func windowWillClose(_ notification: Notification) {
        Self.shown = nil
    }

    private func content() -> NSView {
        let column = NSTableColumn(identifier: .init("section"))
        source.addTableColumn(column)
        source.headerView = nil
        source.style = .sourceList
        // As the sidebar's: a heading stays in its row, laid out as the other rows.
        source.floatsGroupRows = false
        source.dataSource = self
        source.delegate = self
        source.setAccessibilityLabel(String(localized: "What to look for"))
        let sourceScroll = NSScrollView()
        sourceScroll.documentView = source
        sourceScroll.hasVerticalScroller = true
        sourceScroll.autohidesScrollers = true
        sourceScroll.drawsBackground = false
        // The buttons belong to the words, so they stand under those; the source list runs
        // down to the window's bottom, as a sidebar does.
        let side = NSStackView(views: [words.view, NSBox.separator(), footer()])
        side.orientation = .vertical
        // Every part as wide as the side, so the footer's Done goes to its end.
        side.alignment = .width
        side.spacing = 0
        words.view.setContentHuggingPriority(.defaultLow, for: .vertical)
        let split = NSStackView(views: [sourceScroll, side])
        split.spacing = 0
        split.alignment = .top
        sourceScroll.widthAnchor.constraint(equalToConstant: Self.sourceWidth).isActive = true
        sourceScroll.heightAnchor.constraint(equalTo: split.heightAnchor).isActive = true
        side.heightAnchor.constraint(equalTo: split.heightAnchor).isActive = true
        return split
    }

    private func footer() -> NSView {
        let export = SettingsForm.button("Export…") { [weak self] in self?.exportList() }
        let importButton = SettingsForm.button("Import…") { [weak self] in self?.importList() }
        let done = SettingsForm.button("Done") { [weak self] in self?.close() }
        done.keyEquivalent = "\r"
        let row = NSStackView()
        row.setViews([importButton, export], in: .leading)
        row.setViews([done], in: .trailing)
        row.edgeInsets = NSEdgeInsets(
            top: Self.margin, left: Self.margin, bottom: Self.margin, right: Self.margin)
        return row
    }

    /// Shows the counts again, keeping the selection; reading them here makes a change to
    /// the list call this again.
    private func reloadSource() {
        _ = RecognitionListModel.groups.flatMap(\.sections).map(model.count)
        let selected = source.selectedRowIndexes
        source.reloadData()
        source.selectRowIndexes(selected, byExtendingSelection: false)
    }

    private func select(_ section: RecognitionListModel.Section) {
        guard
            let index = rows.firstIndex(where: {
                if case .section(let shown) = $0 { return shown == section }
                return false
            })
        else { return }
        source.selectRowIndexes([index], byExtendingSelection: false)
    }

    // MARK: - Export and import

    private func exportList() {
        guard let window, let data = try? model.exported() else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = String(localized: "Recognition.json")
        panel.beginSheetModal(for: window) { response in
            guard response == .OK, let url = panel.url else { return }
            try? data.write(to: url, options: .atomic)
        }
    }

    private func importList() {
        guard let window else { return }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.beginSheetModal(for: window) { [weak self] response in
            guard response == .OK, let url = panel.url else { return }
            MainActor.assumeIsolated { self?.read(url) }
        }
    }

    private func read(_ url: URL) {
        guard let window else { return }
        do {
            try model.importList(Data(contentsOf: url))
        } catch {
            let alert = NSAlert()
            alert.messageText = String(localized: "This file holds no Recognition list.")
            alert.beginSheetModal(for: window)
        }
    }

    // MARK: - NSTableViewDataSource and NSTableViewDelegate

    func numberOfRows(in tableView: NSTableView) -> Int { rows.count }

    func tableView(_ tableView: NSTableView, isGroupRow row: Int) -> Bool {
        if case .group = rows[row] { return true }
        return false
    }

    func tableView(_ tableView: NSTableView, shouldSelectRow row: Int) -> Bool {
        !self.tableView(tableView, isGroupRow: row)
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int)
        -> NSView?
    {
        switch rows[row] {
        case .group(let title):
            return Self.cell(title)
        case .section(let section):
            let count = model.count(of: section)
            return Self.cell(
                RecognitionWordsPane.title(of: section) + (count > 0 ? "  \(count)" : ""))
        }
    }

    /// A row's text in a cell view, as a source list lays out its rows: the text in the
    /// middle of its row, inside the cell.
    private static func cell(_ text: String) -> NSTableCellView {
        let cell = NSTableCellView()
        let label = NSTextField(labelWithString: text)
        label.lineBreakMode = .byTruncatingTail
        label.translatesAutoresizingMaskIntoConstraints = false
        cell.addSubview(label)
        cell.textField = label
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: cellInset),
            label.trailingAnchor.constraint(
                lessThanOrEqualTo: cell.trailingAnchor, constant: -cellInset),
            label.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
        ])
        return cell
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        guard source.selectedRow >= 0, case .section(let section) = rows[source.selectedRow]
        else { return }
        model.selected = section
    }
}

extension NSBox {
    /// A horizontal line between parts of a window.
    fileprivate static func separator() -> NSBox {
        let box = NSBox()
        box.boxType = .separator
        box.heightAnchor.constraint(equalToConstant: 1).isActive = true
        return box
    }
}
