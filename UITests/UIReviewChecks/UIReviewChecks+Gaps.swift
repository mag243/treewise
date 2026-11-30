import XCTest

/// The UI review's check of a Settings pane's rhythm (ADR 0103): an empty band across the
/// pane, as a form row that is hidden but keeps its spacing leaves.
extension UIReviewChecks {
    /// The most room between one line of a Settings pane and the next: a group's spacing
    /// and a row's, as `SettingsForm` keeps, with a little over for a heading's line.
    static let settingsGap: CGFloat = 30

    /// An empty band across a Settings pane, taller than `settingsGap`, with something above
    /// and below it. Lists count as one element, as what they hold scrolls.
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
        return found
    }
}
