import AppKit
import TreewiseCore
import TreewiseUI

/// The heights of the overview's rows. The outline asks the list for each row's height,
/// which comes from the row's names at the width its view gets; the list tells the outline
/// which rows to ask again: those whose names or side changed (`showChangedRows`), and
/// all when the width did.
extension NameReviewList {
    static let groupRowHeight: CGFloat = 24

    /// The width the outline gives a row's view: less inside the group, which indents.
    struct RowWidths: Equatable {
        var top: CGFloat?
        var inGroup: CGFloat?
    }

    /// Which rows the outline asks the height of again.
    enum Remeasure {
        /// Every row.
        case all
        /// The rows the outline has made views for.
        case made
    }

    /// The width of a row's view, in the group or at the top; the column's until the
    /// outline has a row to give it.
    func rowWidth(inGroup: Bool) -> CGFloat {
        (inGroup ? rowWidths.inGroup : rowWidths.top)
            ?? outline.tableColumns.first?.width ?? outline.bounds.width
    }

    /// Takes the widths the outline gives its rows' views now, and has it ask the heights
    /// again where they changed: while the user drags the window's edge only of the rows it
    /// has made, which are those in sight, and of all once the drag ends.
    func widthChanged() {
        var widths = RowWidths()
        if outline.numberOfRows > 0 {
            widths.top = outline.frameOfCell(atColumn: 0, row: 0).width
        }
        if let first = shownHidden.first, case let row = row(of: first), row >= 0 {
            widths.inGroup = outline.frameOfCell(atColumn: 0, row: row).width
        }
        guard widths != rowWidths else { return }
        rowWidths = widths
        measureRows(outline.inLiveResize ? .made : .all)
    }

    func measureRows(_ which: Remeasure) {
        var rows = IndexSet()
        switch which {
        case .all:
            rows = IndexSet(integersIn: 0..<outline.numberOfRows)
        case .made:
            outline.enumerateAvailableRowViews { _, row in rows.insert(row) }
        }
        measureRows(rows)
    }

    /// Has the outline ask the height of `rows` again, at once: a row that grows as its
    /// name is typed must not show the name over the next row meanwhile.
    func measureRows(_ rows: IndexSet) {
        guard !rows.isEmpty else { return }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0
            outline.noteHeightOfRows(withIndexesChanged: rows)
        }
    }
}
