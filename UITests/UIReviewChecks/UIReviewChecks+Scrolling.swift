#if canImport(AppKit)
    import AppKit
    import XCTest

    /// Checks of how a Mac's list scrolls (ADR 0103), which shows on a Mac that always shows its
    /// scroll bars, as one with a mouse does.
    extension UIReviewChecks {
        /// The highest a table's row of headers is.
        private static let highestHeader: CGFloat = 32

        /// What a list's scrolling shows amiss.
        static func scrolling(_ lists: [any XCUIElementSnapshot]) -> [UIReviewFinding] {
            lists.flatMap { emptyScroller($0) + rowUnderHeader($0) + topOfRow($0) }
        }

        /// The most a frame may be higher than the one line of text in it.
        private static let lineSlack: CGFloat = 4

        /// A text of one line whose frame fills a higher row of a table: a label draws from its
        /// top, so it sits against the row above, or the headers, instead of in the middle.
        private static func topOfRow(_ list: any XCUIElementSnapshot) -> [UIReviewFinding] {
            guard header(of: list) != nil else { return [] }
            let line = NSLayoutManager().defaultLineHeight(for: listFont)
            return rows(in: list).flatMap(descendants).compactMap { text in
                guard text.elementType == .staticText, let words = text.value as? String,
                    !words.isEmpty, text.frame.height > line + lineSlack,
                    (words as NSString).size(withAttributes: [.font: listFont]).width
                        <= text.frame.width
                else { return nil }
                return finding(
                    "topOfRow", text, "one line of \(line) in a frame \(text.frame.height) high")
            }
        }

        /// The font a line of this height is in: the lists' own, or the small one of a note.
        static func font(ofLine height: CGFloat) -> NSFont {
            height < NSLayoutManager().defaultLineHeight(for: listFont)
                ? .systemFont(ofSize: NSFont.smallSystemFontSize) : listFont
        }

        /// A scroll bar beside a list whose rows all show, with nothing to scroll to; the
        /// headers then stop short of the list's end too.
        private static func emptyScroller(_ list: any XCUIElementSnapshot) -> [UIReviewFinding] {
            let isTable = list.children.contains { [.table, .outline].contains($0.elementType) }
            let bar = list.children.first {
                $0.elementType == .scrollBar && $0.frame.height > $0.frame.width
            }
            guard isTable, let bar else { return [] }
            let rows = rows(in: list)
            let (top, bottom) = (rows.map(\.frame.minY).min(), rows.map(\.frame.maxY).max())
            let needed = (bottom ?? 0) - (top ?? 0) + (header(of: list)?.height ?? 0)
            guard needed <= list.frame.height else { return [] }
            return [
                finding(
                    "emptyScroller", bar,
                    "its list needs \(needed) of the \(list.frame.height) it has")
            ]
        }

        /// A first row partly under the headers, as a list that opens scrolled.
        private static func rowUnderHeader(_ list: any XCUIElementSnapshot) -> [UIReviewFinding] {
            guard let header = header(of: list),
                let first = rows(in: list).min(by: { $0.frame.minY < $1.frame.minY })
            else { return [] }
            let under = header.maxY - first.frame.minY
            guard under > tolerance, under < first.frame.height else { return [] }
            return [finding("rowUnderHeader", first, "\(under) of it under the headers")]
        }

        /// The frame of a table's row of headers, at the top of its list.
        private static func header(of list: any XCUIElementSnapshot) -> CGRect? {
            descendants(of: list).first {
                $0.elementType == .button && $0.frame.height <= highestHeader
                    && abs($0.frame.minY - list.frame.minY) <= 2 * tolerance
            }?.frame
        }

        private static func rows(in list: any XCUIElementSnapshot) -> [any XCUIElementSnapshot] {
            descendants(of: list).filter {
                [.tableRow, .outlineRow].contains($0.elementType) && !$0.frame.isEmpty
            }
        }

        private static func descendants(of element: any XCUIElementSnapshot)
            -> [any XCUIElementSnapshot]
        {
            element.children + element.children.flatMap(descendants)
        }
    }
#endif
