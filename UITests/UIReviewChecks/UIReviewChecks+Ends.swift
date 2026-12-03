import XCTest

/// Checks of where things end: a table's columns and a window's bottom row of buttons
/// (ADR 0103).
extension UIReviewChecks {
    /// How far a table's last column may end before the table's own end, as a scroller
    /// takes its room.
    static let columnSlack: CGFloat = 20
    /// How close to a window's bottom a button sits to belong to its bottom row.
    static let bottomBand: CGFloat = 60
    /// The most room after the last button of a window's bottom row: about two margins.
    static let bottomRowEnd: CGFloat = 2 * settingsMargin

    /// A table with a header whose columns stop short of its width, so an empty column
    /// shows at its end.
    static func shortColumns(_ lists: [any XCUIElementSnapshot]) -> [UIReviewFinding] {
        lists.flatMap { list in
            list.children.filter { $0.elementType == .table }.compactMap { table in
                let columns = table.children.filter { $0.elementType == .tableColumn }
                guard !columns.isEmpty, let end = columns.map(\.frame.maxX).max() else {
                    return nil
                }
                let shown = min(table.frame.maxX, list.frame.maxX)
                guard shown - end > columnSlack else { return nil }
                return finding(
                    "shortColumns", table,
                    "its columns end \(shown - end) before its end, leaving an empty column")
            }
        }
    }

    /// A window's bottom row of buttons whose last button stops short of the window's end,
    /// as buttons bunched in the middle: a Mac window keeps its last button, as Done, at
    /// the end of the row.
    static func bottomRowShort(_ leaves: [Placed], window: CGRect) -> [UIReviewFinding] {
        let bottom = leaves.filter { item in
            let frame = item.snapshot.frame
            return item.snapshot.elementType == .button && item.list == nil && !frame.isEmpty
                && frame.maxY > window.maxY - bottomBand && frame.minY > window.midY
        }
        guard bottom.count > 1,
            let last = bottom.max(by: { $0.snapshot.frame.maxX < $1.snapshot.frame.maxX })
        else { return [] }
        let room = window.maxX - last.snapshot.frame.maxX
        guard room > bottomRowEnd else { return [] }
        return [
            finding(
                "bottomRowShort", last.snapshot,
                "\(room) after the last button of the window's bottom row, more than \(bottomRowEnd)"
            )
        ]
    }
}
