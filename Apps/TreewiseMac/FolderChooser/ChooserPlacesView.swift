import AppKit
import TreewiseCore
import TreewiseUI

/// The sidebar's favorites and locations beside the folders, where only a folder is chosen
/// (ADR 0204). A click shows the folders in one.
@MainActor
final class ChooserPlacesView: ChooserColumn, NSTableViewDataSource, NSTableViewDelegate {
    private enum Row {
        case heading(String)
        case place(FileItem)
    }

    private let model: FolderChooserModel
    private let table = NSTableView()
    private var rows: [Row] = []

    init(model: FolderChooserModel) {
        self.model = model
        super.init(frame: .zero)
        orientation = .vertical
        let list = ChooserList.scroll(table, label: String(localized: "Places"))
        table.setAccessibilityIdentifier("folderChooserPlaces")
        table.dataSource = self
        table.delegate = self
        setViews([list], in: .top)
        list.widthAnchor.constraint(equalTo: widthAnchor).isActive = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    func update() {
        let groups = [
            (String(localized: "Favorites"), model.favorites),
            (String(localized: "Locations"), model.locations),
        ]
        let places = groups.flatMap { title, items in
            items.isEmpty ? [] : [Row.heading(title)] + items.map(Row.place)
        }
        if places.count != rows.count {
            rows = places
            table.reloadData()
        }
        // The folder shown is marked while it is a place itself.
        let index = rows.firstIndex {
            if case .place(let item) = $0 { return item.id == model.shown }
            return false
        }
        if let index {
            table.selectRowIndexes([index], byExtendingSelection: false)
        } else {
            table.deselectAll(nil)
        }
    }

    func numberOfRows(in tableView: NSTableView) -> Int { rows.count }

    func tableView(_ tableView: NSTableView, shouldSelectRow row: Int) -> Bool {
        if case .place = rows[row] { return true }
        return false
    }

    func tableView(_ tableView: NSTableView, viewFor column: NSTableColumn?, row: Int) -> NSView? {
        switch rows[row] {
        case .heading(let title):
            let heading = ChooserList.heading(title)
            heading.font = .systemFont(ofSize: NSFont.smallSystemFontSize, weight: .semibold)
            return SettingsList.cell(heading)
        case .place(let item): return ChooserList.row(item)
        }
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        guard rows.indices.contains(table.selectedRow),
            case .place(let item) = rows[table.selectedRow], item.id != model.shown
        else { return }
        Task { await model.show(item.id) }
    }
}
