import XCTest

/// The UI review's check of a Settings pane's rhythm (ADR 0103): an empty band across the
/// pane, as a form row that is hidden but keeps its spacing leaves.
extension UIReviewChecks {
    /// The most room between one line of a Settings pane and the next: a group's spacing
    /// and a row's, as `SettingsForm` keeps, with a little over for a heading's line.
    static let settingsGap: CGFloat = 30

    /// An empty band across a Settings pane, taller than `settingsGap`, with something above
    /// and below it, or under the pane's last line down to the window's bottom, as a pane
    /// higher than what it holds leaves. Lists count as one element, as what they hold
    /// scrolls.
    static func emptyBands(_ placed: [Placed], window: CGRect) -> [UIReviewFinding] {
        // The toolbar of tabs above the pane keeps its own room to the pane.
        let toolbar = placed.first { $0.snapshot.elementType == .toolbar }?.snapshot.frame
        let shown = placed.filter { item in
            let frame = item.snapshot.frame
            guard !frame.isEmpty, item.list == nil, window.intersects(frame),
                !(toolbar.map { frame.maxY <= $0.maxY + 1 } ?? false)
            else { return false }
            return item.snapshot.elementType == .scrollView
                || leafTypes.contains(item.snapshot.elementType)
        }
        .filter { !$0.snapshot.identifier.hasPrefix("_XCUI") }
        .sorted { $0.snapshot.frame.minY < $1.snapshot.frame.minY }
        var lowest: CGFloat?
        var found: [UIReviewFinding] = []
        for item in shown {
            let frame = item.snapshot.frame
            if let lowest, frame.minY - lowest > settingsGap {
                found.append(
                    finding(
                        "emptyBand", item.snapshot,
                        "\(frame.minY - lowest) of empty room above it, more than \(settingsGap)"))
            }
            lowest = max(lowest ?? frame.maxY, frame.maxY)
        }
        // A pane higher than what it holds: the room under its last line is a margin's.
        if let lowest,
            let last = shown.max(by: { $0.snapshot.frame.maxY < $1.snapshot.frame.maxY }),
            window.maxY - lowest > settingsGap
        {
            found.append(
                finding(
                    "emptyFoot", last.snapshot,
                    "\(window.maxY - lowest) of empty room under it, more than \(settingsGap)"))
        }
        return found
    }

    /// A list in Settings that does not take the pane's width between its margins.
    static func notSpanning(_ lists: [any XCUIElementSnapshot], window: CGRect)
        -> [UIReviewFinding]
    {
        let left = window.minX + settingsMargin
        let width = window.width - 2 * settingsMargin
        return lists.compactMap { list in
            let frame = list.frame
            guard abs(frame.minX - left) > tolerance || abs(frame.width - width) > tolerance
            else { return nil }
            return finding(
                "paneWidth", list,
                "x \(frame.minX - window.minX), \(frame.width) wide; the pane's lists start at \(settingsMargin) and are \(width) wide"
            )
        }
    }
}
