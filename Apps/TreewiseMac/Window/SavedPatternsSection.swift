import AppKit
import TreewiseCore
import TreewiseUI

/// The saved patterns in Settings (ADR 0068), as Mail lists its rules: a list of their
/// names, the default marked, put in order by dragging; + and − below it, Make Default,
/// and the selected one's name and pattern in labelled fields beneath, the pattern in the
/// colours of its fields and with the problem of its form. The last pattern stays.
@MainActor
final class SavedPatternsSection: NSObject, NSTableViewDataSource, NSTableViewDelegate {
    private static let listHeight: CGFloat = 126
    private static let width = SettingsList.width
    private static let spacing: CGFloat = 8
    private static let checkSpacing: CGFloat = 6
    private static let dragType = NSPasteboard.PasteboardType("me.m-domain.treewise.pattern")

    let settings: BrowserSettings
    let table = NSTableView()
    private let editor: SavedPatternEditor
    private var contextMenu: SettingsListMenu?
    private lazy var remove = ActionButton(
        title: String(localized: "Delete Pattern"), symbol: "minus"
    ) { [weak self] in self?.removeSelected() }
    private lazy var makeDefault = SettingsForm.button("Make Default") { [weak self] in
        guard let self, let selected else { return }
        settings.savedPatterns.makeDefault(selected.id)
    }
    private var shown: [SavedPattern] = []
    private var shownDefault: SavedPattern.ID?
    private var selection: SavedPattern.ID?

    /// Reads again which add-ons work and are on, as after a key entered in the Add-ons tab.
    func refreshAddOns() { editor.refreshAddOns() }

    init(settings: BrowserSettings) {
        self.settings = settings
        editor = SavedPatternEditor(settings: settings)
        super.init()
    }

    private var patterns: SavedPatterns { settings.savedPatterns }
    var selected: SavedPattern? {
        patterns.patterns.first { $0.id == selection } ?? patterns.patterns.first
    }

    /// The section's views, one under the other.
    func makeView() -> NSView {
        let header = SettingsList.heading(String(localized: "Name Patterns"))
        let note = SettingsList.note(
            String(
                localized:
                    "Folders without their own pattern get the default. Change a pattern, and folders that use it are offered the new version."
            ))
        let stack = NSStackView(views: [header, list(), buttons(), editor.makeView(), note])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = Self.spacing
        Observing.follow(self) { $0.update() }
        return stack
    }

    private func list() -> NSView {
        let column = NSTableColumn(identifier: .init("pattern"))
        table.addTableColumn(column)
        table.dataSource = self
        table.delegate = self
        table.registerForDraggedTypes([Self.dragType])
        table.setAccessibilityLabel(String(localized: "Name Patterns"))
        contextMenu = SettingsListMenu(for: table) { [weak self] _ in
            self?.patternMenuItems() ?? []
        }
        return SettingsList.scroll(table, height: Self.listHeight)
    }

    private func buttons() -> NSView {
        let addPattern: @MainActor () -> Void = { [weak self] in self?.addPattern() }
        let add = ActionButton(
            title: String(localized: "Add Pattern"), symbol: "plus", run: addPattern)
        remove.toolTip = String(localized: "Remove")
        let row = NSStackView()
        row.setViews([add, remove], in: .leading)
        row.setViews([makeDefault], in: .trailing)
        row.widthAnchor.constraint(equalToConstant: Self.width).isActive = true
        return row
    }

    private func update() {
        let patterns = settings.savedPatterns
        if patterns.patterns != shown || patterns.defaultPattern.id != shownDefault {
            shown = patterns.patterns
            shownDefault = patterns.defaultPattern.id
            table.reloadData()
        }
        let selected = selected
        if let row = shown.firstIndex(where: { $0.id == selected?.id }),
            table.selectedRow != row
        {
            table.selectRowIndexes([row], byExtendingSelection: false)
        }
        remove.isEnabled = shown.count > 1
        makeDefault.isEnabled = selected?.id != patterns.defaultPattern.id
        editor.edit(selected)
    }

    /// Keeps the pattern being typed, as the user leaves the list.
    func commitEditing() {
        editor.commit()
    }

    private func addPattern() {
        if case .success(let id) = settings.savedPatterns.save(
            name: String(localized: "New Pattern"), text: "{date:yyyy.MM.dd} {text}")
        {
            choose(id)
        }
    }

    func removeSelected() {
        guard let selected else { return }
        settings.savedPatterns.remove(selected.id)
        choose(settings.savedPatterns.patterns.first?.id)
    }

    func choose(_ id: SavedPattern.ID?) {
        editor.commit()
        selection = id
        update()
    }

    // MARK: - NSTableViewDataSource and NSTableViewDelegate

    func numberOfRows(in tableView: NSTableView) -> Int {
        shown.count
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int)
        -> NSView?
    {
        let pattern = shown[row]
        let isDefault = pattern.id == shownDefault
        let check = NSImageView(
            image: NSImage(
                systemSymbolName: "checkmark",
                accessibilityDescription: String(localized: "Default"))
                ?? NSImage())
        check.contentTintColor = .controlAccentColor
        check.alphaValue = isDefault ? 1 : 0
        check.setAccessibilityElement(isDefault)
        let name = NSTextField(labelWithString: pattern.name)
        let cell = NSStackView(views: [check, name])
        cell.spacing = Self.checkSpacing
        return cell
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        let row = table.selectedRow
        guard shown.indices.contains(row), shown[row].id != selection else { return }
        choose(shown[row].id)
    }

    func tableView(_ tableView: NSTableView, pasteboardWriterForRow row: Int)
        -> (any NSPasteboardWriting)?
    {
        let item = NSPasteboardItem()
        item.setString(String(row), forType: Self.dragType)
        return item
    }

    func tableView(
        _ tableView: NSTableView, validateDrop info: any NSDraggingInfo, proposedRow row: Int,
        proposedDropOperation dropOperation: NSTableView.DropOperation
    ) -> NSDragOperation {
        guard info.draggingSource as? NSTableView === table else { return [] }
        tableView.setDropRow(row, dropOperation: .above)
        return .move
    }

    func tableView(
        _ tableView: NSTableView, acceptDrop info: any NSDraggingInfo, row: Int,
        dropOperation: NSTableView.DropOperation
    ) -> Bool {
        guard
            let text = info.draggingPasteboard.pasteboardItems?.first?.string(
                forType: Self.dragType),
            let from = Int(text)
        else { return false }
        settings.savedPatterns.move(fromOffsets: [from], toOffset: row)
        return true
    }
}
