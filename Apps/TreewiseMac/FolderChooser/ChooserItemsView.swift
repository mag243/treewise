import AppKit
import TreewiseCore
import TreewiseUI

/// What goes along with Move to or Copy to (ADR 0204): everything in the folder the user is
/// in, with a checkbox each and one for all. It does not go into folders.
@MainActor
final class ChooserItemsView: NSStackView, NSTableViewDataSource, NSTableViewDelegate {
    private let model: FolderChooserModel
    private let table = NSTableView()
    private lazy var all = CheckAllBox { [model] in model.setAllChecked($0) }
    private var shown: Set<FileItem.ID> = []

    init(model: FolderChooserModel, folderName: String) {
        self.model = model
        super.init(frame: .zero)
        orientation = .vertical
        alignment = .leading
        spacing = SheetLayout.spacing / 2
        let heading = ChooserList.heading(
            String(localized: "From “\(ShortName.text(folderName, most: ShortName.mostInTitle))”"))
        heading.toolTip = folderName
        let list = ChooserList.scroll(table, label: String(localized: "What goes along"))
        table.setAccessibilityIdentifier("folderChooserItems")
        table.selectionHighlightStyle = .none
        table.dataSource = self
        table.delegate = self
        table.target = self
        table.action = #selector(clicked)
        setViews([heading, all, list], in: .top)
        for view in [heading, list] {
            view.widthAnchor.constraint(equalTo: widthAnchor).isActive = true
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    private var items: [FileItem] { model.sending?.items ?? [] }

    func update() {
        guard let checked = model.sending?.checked else { return }
        all.title = String(localized: "\(checked.count) of \(items.count) checked")
        all.show(checked.count, of: items.count)
        guard checked != shown else { return }
        let changed = checked.symmetricDifference(shown)
        shown = checked
        table.reloadData(
            forRowIndexes: IndexSet(items.indices.filter { changed.contains(items[$0].id) }),
            columnIndexes: [0])
    }

    /// A click anywhere in a row checks it, as one on its checkbox does.
    @objc private func clicked() {
        guard items.indices.contains(table.clickedRow) else { return }
        let id = items[table.clickedRow].id
        model.setChecked(id, !shown.contains(id))
    }

    func numberOfRows(in tableView: NSTableView) -> Int { items.count }

    func tableView(_ tableView: NSTableView, shouldSelectRow row: Int) -> Bool { false }

    func tableView(_ tableView: NSTableView, viewFor column: NSTableColumn?, row: Int) -> NSView? {
        let item = items[row]
        let box = ClosureCheckbox(title: "") { [model] in model.setChecked(item.id, $0) }
        box.state = model.sending?.checked.contains(item.id) == true ? .on : .off
        box.setAccessibilityLabel(item.name)
        return ChooserList.row(item, leading: box)
    }
}
