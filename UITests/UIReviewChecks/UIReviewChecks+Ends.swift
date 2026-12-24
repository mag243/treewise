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

    /// What a Mac window shows amiss at its ends: its row of buttons, its sidebar and how its
    /// lists scroll.
    static func windowEnds(
        _ leaves: [Placed], lists: [any XCUIElementSnapshot], window: CGRect
    ) -> [UIReviewFinding] {
        #if canImport(AppKit)
            let scrolled = scrolling(lists)
        #else
            let scrolled: [UIReviewFinding] = []
        #endif
        return bottomRowShort(leaves, window: window) + bottomRowLow(leaves, window: window)
            + sidebarShort(lists, window: window) + scrolled
    }

    /// The most a Settings window is high: a pane of 640 points under the title and the
    /// row of tabs, which the smallest screen Treewise runs on shows whole, a GitHub
    /// runner's of 768 points among them (ADR 0023).
    static let settingsWindowMost: CGFloat = 728

    /// A Mac's Settings window higher than the smallest screen shows, as a tab that grew
    /// with too many rows: its last rows would be off the screen, where nothing scrolls to
    /// them.
    static func tallWindow(_ window: any XCUIElementSnapshot) -> [UIReviewFinding] {
        let height = window.frame.height
        guard window.elementType == .window, height > settingsWindowMost else { return [] }
        return [
            finding("tallWindow", window, "\(height) high, more than \(settingsWindowMost)")
        ]
    }

    /// The least room under a button of a window's bottom row.
    static let bottomRowFoot: CGFloat = 8

    /// A button of a window's bottom row against the window's bottom or cut by it, as a
    /// row that what is above it pushed down.
    static func bottomRowLow(_ leaves: [Placed], window: CGRect) -> [UIReviewFinding] {
        leaves.compactMap { item in
            let frame = item.snapshot.frame
            guard item.snapshot.elementType == .button, item.list == nil, !frame.isEmpty,
                frame.minY > window.midY, window.maxY - frame.maxY < bottomRowFoot,
                !item.snapshot.title.isEmpty || !item.snapshot.label.isEmpty
            else { return nil }
            return finding(
                "bottomRowLow", item.snapshot,
                "\(window.maxY - frame.maxY) under it to the window's bottom, less than \(bottomRowFoot)"
            )
        }
    }

    /// The least part of a window's height a list at its start takes to count as a sidebar.
    static let sidebarPart: CGFloat = 0.6

    /// A sidebar, a list at the window's start over most of its height, that stops before
    /// the window's bottom, as one with a row of buttons running under it: a sidebar is a
    /// column down to the bottom.
    static func sidebarShort(_ lists: [any XCUIElementSnapshot], window: CGRect)
        -> [UIReviewFinding]
    {
        lists.compactMap { list in
            let frame = list.frame
            guard abs(frame.minX - window.minX) <= tolerance, frame.width < window.width / 2,
                frame.height > window.height * sidebarPart,
                window.maxY - frame.maxY > tolerance
            else { return nil }
            return finding(
                "sidebarShort", list,
                "ends \(window.maxY - frame.maxY) before the window's bottom")
        }
    }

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

    /// A window's bottom row of buttons whose last one stops short of the window's end, as
    /// buttons bunched in the middle: a Mac window keeps its last button, as Done, at the
    /// end of the row. A pop-up or menu button ends a row as a button does.
    static func bottomRowShort(_ leaves: [Placed], window: CGRect) -> [UIReviewFinding] {
        let ends: Set<XCUIElement.ElementType> = [.button, .popUpButton, .menuButton]
        let row = leaves.filter { item in
            let frame = item.snapshot.frame
            return ends.contains(item.snapshot.elementType) && item.list == nil && !frame.isEmpty
                && frame.maxY > window.maxY - bottomBand && frame.minY > window.midY
        }
        guard row.filter({ $0.snapshot.elementType == .button }).count > 1,
            let last = row.max(by: { $0.snapshot.frame.maxX < $1.snapshot.frame.maxX })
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

extension UIReviewChecks {
    /// The least width of a text that counts as a title or a note; a form's label, which
    /// ends in a colon and lines up at its end, never counts.
    static let raggedTextWidth: CGFloat = 150
    /// The most two starts may differ to count as meant to line up.
    static let raggedReach: CGFloat = 40

    /// Titles and notes in one group that nearly start at the same place: meant to line up,
    /// as a group's rows, but one is pushed in (ADR 0103).
    static func raggedStarts(_ leaves: [Placed]) -> [UIReviewFinding] {
        let texts = leaves.filter { item in
            item.snapshot.elementType == .staticText && item.list == nil
                && item.holder?.elementType == .group
                && item.snapshot.frame.width >= raggedTextWidth
                && !((item.snapshot.value as? String) ?? item.snapshot.label).hasSuffix(":")
        }
        var found: [UIReviewFinding] = []
        for (index, text) in texts.enumerated() {
            for other in texts[(index + 1)...] {
                guard let holder = text.holder, let otherHolder = other.holder,
                    holder.frame == otherHolder.frame
                else { continue }
                let off = abs(text.snapshot.frame.minX - other.snapshot.frame.minX)
                guard off > centreSlack, off <= raggedReach else { continue }
                let inner = text.snapshot.frame.minX > other.snapshot.frame.minX ? text : other
                found.append(
                    finding(
                        "raggedStarts", inner.snapshot,
                        "starts \(off) from a text it lines up with in its group"))
            }
        }
        return Array(Set(found))
    }
}
