import AppKit
import TreewiseCore
import TreewiseUI

/// The list of files in the overview of proposed names, an outline: the rows that ask
/// something of the user, then a group of the names that already fit, closed at first, as
/// they ask nothing. Selecting a row edits its name; the list follows the selection.
@MainActor
final class NameReviewList: NSObject, NSOutlineViewDataSource, NSOutlineViewDelegate {
    let model: NameReviewModel
    let outline = NameReviewOutline()
    let nameField = NameReviewField()
    /// The group of names that already fit.
    private let fittingGroup = NameReviewFittingGroup()
    /// The outline's items for the files, one object for each, as an outline knows its
    /// items by identity.
    private var items: [FileItem.ID: NameReviewRowItem] = [:]
    private var shownIDs: [FileItem.ID] = []
    private(set) var shownHidden: [FileItem.ID] = []
    private var shownSelection: FileItem.ID?
    private var isApplyingState = false
    private(set) lazy var sizer = NameReviewRowSizer(model: model)
    /// What decided the height each row has in the outline.
    var measured: [FileItem.ID: NameReviewRowContent] = [:]
    /// The width the outline gives a row's view, at the top and in the group.
    var rowWidths = RowWidths()
    private var columnObserver: (any NSObjectProtocol)?

    init(model: NameReviewModel) {
        self.model = model
        super.init()
    }

    /// The outline in a scroll view.
    func makeView() -> NSView {
        let column = NSTableColumn(identifier: .init("file"))
        outline.addTableColumn(column)
        outline.outlineTableColumn = column
        outline.headerView = nil
        // The column fills the outline, so one that grew to indent the group's rows would
        // make the outline wider than what shows of it, and an inset outline then draws its
        // rows from edge to edge. The group's rows indent within the column's width.
        outline.autoresizesOutlineColumn = false
        outline.style = .inset
        // Rows of two lines each, many alike: a band behind every other row keeps them
        // apart, as in the Finder's list.
        outline.usesAlternatingRowBackgroundColors = true
        outline.dataSource = self
        outline.delegate = self
        outline.target = self
        outline.doubleAction = #selector(editClickedRow)
        outline.keys = { [weak self] event in self?.handle(event) ?? false }
        outline.liveResizeEnded = { [weak self] in self?.measureRows(.all) }
        columnObserver = NotificationCenter.default.addObserver(
            forName: NSTableView.columnDidResizeNotification, object: outline, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.widthChanged() }
        }
        let scroll = NSScrollView()
        scroll.documentView = outline
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        Observing.follow(self) { $0.update() }
        return scroll
    }

    private func update() {
        let ids = model.rows.map(\.id)
        let hidden = model.hiddenRows.map(\.id)
        _ = model.session
        _ = model.conflicts
        _ = model.readingCount
        isApplyingState = true
        defer { isApplyingState = false }
        if ids != shownIDs || hidden != shownHidden {
            shownIDs = ids
            shownHidden = hidden
            measured = [:]
            outline.reloadData()
            widthChanged()
        } else {
            showRows()
            measureRows(.changed)
        }
        fittingGroup.title = hiddenLine
        selectModelRow()
    }

    /// Shows every row the list has made as the review has it now, without making them
    /// again, so the name being typed keeps its editor. That is more than the rows on
    /// screen: the list makes some beyond its edge ahead of a scroll, and shows them as
    /// they were made when they scroll into sight.
    private func showRows() {
        outline.enumerateAvailableRowViews { rowView, row in
            let view = rowView.view(atColumn: 0)
            (view as? NameReviewRowView)?
                .show(
                    isSelected: (outline.item(atRow: row) as? NameReviewRowItem)?.id
                        == model.selectedID)
            (view as? NameReviewFittingGroupView)?.show(fittingGroup.title)
        }
    }

    private func selectModelRow() {
        let selected = model.selectedID
        defer { shownSelection = selected }
        guard let selected else { return outline.deselectAll(nil) }
        if shownHidden.contains(selected) { outline.expandItem(fittingGroup) }
        let row = outline.row(forItem: item(for: selected))
        guard row >= 0 else { return }
        if outline.selectedRow != row {
            outline.selectRowIndexes([row], byExtendingSelection: false)
        }
        if shownSelection != selected {
            outline.scrollRowToVisible(row)
            // A Quick Look panel that is shown follows the selection, as in the list.
            QuickLookSource.shared.follow([selected.diskURL].compactMap { $0 })
        }
    }

    private var hiddenLine: String {
        let skipped = model.hiddenRows.filter { model.isAlwaysSkipped($0.id) }.count
        let fitting = model.hiddenRows.count - skipped
        return skipped == 0
            ? String(localized: "\(fitting) files already fit")
            : String(localized: "\(fitting) files already fit, \(skipped) always skipped")
    }

    // MARK: - Editing and keys

    @objc private func editClickedRow() {
        let row = outline.clickedRow
        guard let id = (outline.item(atRow: row) as? NameReviewRowItem)?.id else { return }
        model.selectedID = id
        edit(id)
    }

    /// Gives the name of `id` the keyboard focus, once its row shows the field. A name that
    /// fits starts with its stem selected, to type another (ADR 0138).
    private func edit(_ id: FileItem.ID) {
        let fits = model.session?.entry(id)?.restsFitting == true
        Task { @MainActor [nameField] in nameField.startEditing(selectingStem: fits) }
    }

    /// The overview's keys while the list has the focus: Return edits the name and Space
    /// shows the file, as in the file list; ← and → step through the options, A approves
    /// and S skips.
    private func handle(_ event: NSEvent) -> Bool {
        guard event.modifierFlags.isDisjoint(with: .deviceIndependentFlagsMask),
            let id = model.selectedID
        else { return false }
        switch event.keyCode {
        case KeyCode.returnKey:
            guard let entry = model.session?.entry(id), !entry.isOutOfScope else { return false }
            edit(id)
            return true
        case KeyCode.space:
            QuickLookSource.shared.toggle([id.diskURL].compactMap { $0 })
            return true
        case KeyCode.leftArrow: return model.handle(.previous, isTyping: false)
        case KeyCode.rightArrow: return model.handle(.next, isTyping: false)
        default: break
        }
        switch event.charactersIgnoringModifiers {
        case "a": return model.handle(.approve, isTyping: false)
        case "s": return model.handle(.skip, isTyping: false)
        default: return false
        }
    }

    // MARK: - NSOutlineViewDataSource and NSOutlineViewDelegate

    func outlineView(_ outlineView: NSOutlineView, numberOfChildrenOfItem item: Any?) -> Int {
        if item == nil { return shownIDs.count + (shownHidden.isEmpty ? 0 : 1) }
        return item is NameReviewFittingGroup ? shownHidden.count : 0
    }

    func outlineView(_ outlineView: NSOutlineView, child index: Int, ofItem item: Any?) -> Any {
        if item is NameReviewFittingGroup { return self.item(for: shownHidden[index]) }
        return index < shownIDs.count ? self.item(for: shownIDs[index]) : fittingGroup
    }

    func outlineView(_ outlineView: NSOutlineView, isItemExpandable item: Any) -> Bool {
        item is NameReviewFittingGroup
    }

    /// The height a row needs for its names at the width the outline gives its view: the
    /// outline knows every row's height from the start, so it keeps its place as it scrolls.
    func outlineView(_ outlineView: NSOutlineView, heightOfRowByItem item: Any) -> CGFloat {
        guard let id = (item as? NameReviewRowItem)?.id, let content = content(of: id) else {
            return Self.groupRowHeight
        }
        measured[id] = content
        let inGroup = outlineView.level(forItem: item) > 0
        return sizer.layout(of: content, id: id, width: rowWidth(inGroup: inGroup)).height
    }

    func outlineViewItemDidExpand(_ notification: Notification) {
        widthChanged()
    }

    func outlineView(
        _ outlineView: NSOutlineView, viewFor tableColumn: NSTableColumn?, item: Any
    ) -> NSView? {
        if item is NameReviewFittingGroup {
            let view = NameReviewFittingGroupView { [weak self] in self?.toggleFittingGroup() }
            view.show(fittingGroup.title)
            return view
        }
        guard let id = (item as? NameReviewRowItem)?.id else { return nil }
        let view = NameReviewRowView(id: id, model: model, nameField: nameField, sizer: sizer)
        view.show(isSelected: id == model.selectedID)
        return view
    }

    private func toggleFittingGroup() {
        if outline.isItemExpanded(fittingGroup) {
            outline.collapseItem(fittingGroup)
        } else {
            outline.expandItem(fittingGroup)
        }
    }

    func outlineView(_ outlineView: NSOutlineView, shouldSelectItem item: Any) -> Bool {
        !(item is NameReviewFittingGroup)
    }

    func outlineViewSelectionDidChange(_ notification: Notification) {
        guard !isApplyingState,
            let id = (outline.item(atRow: outline.selectedRow) as? NameReviewRowItem)?.id
        else { return }
        model.selectedID = id
    }

    /// The file of the row at `row`; nil for the group's row.
    func id(atRow row: Int) -> FileItem.ID? {
        (outline.item(atRow: row) as? NameReviewRowItem)?.id
    }

    /// The row of the file `id`; negative while its group is closed.
    func row(of id: FileItem.ID) -> Int {
        outline.row(forItem: item(for: id))
    }

    private func item(for id: FileItem.ID) -> NameReviewRowItem {
        if let item = items[id] { return item }
        let item = NameReviewRowItem(id: id)
        items[id] = item
        return item
    }
}
