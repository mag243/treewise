import XCTest

/// What lies outside the window, list or row it belongs to (ADR 0103).
extension UIReviewChecks {
    /// A text or control outside its window, its list or its row: cut off on screen.
    static func outside(_ leaves: [Placed], window: CGRect) -> [UIReviewFinding] {
        leaves.compactMap { leaf in
            let frame = leaf.snapshot.frame
            guard !frame.isEmpty else { return nil }
            if !contains(window, frame), !isScrolledAside(leaf, window: window) {
                return finding(
                    "outsideWindow", leaf.snapshot, "\(frame) beyond the window \(window)")
            }
            // A list with a scroller shows the rest of a row it cuts off when scrolled.
            if let list = leaf.list, !leaf.listScrolls, !contains(list, frame) {
                return finding("cutByList", leaf.snapshot, "\(frame) cut by its list \(list)")
            }
            if let holder = leaf.holder, !holder.frame.isEmpty, !contains(holder.frame, frame) {
                return finding(
                    "outsideParent", leaf.snapshot,
                    "\(frame) beyond its \(name(of: holder.elementType)) \(holder.frame)")
            }
            return nil
        }
    }

    /// Whether an element is past the side of the window only because its list, itself in the
    /// window, scrolls sideways to it: not cut off, as above and below it fits.
    private static func isScrolledAside(_ leaf: Placed, window: CGRect) -> Bool {
        guard leaf.listScrollsAside, let list = leaf.list, contains(window, list) else {
            return false
        }
        let frame = leaf.snapshot.frame
        return frame.minY >= window.minY - tolerance && frame.maxY <= window.maxY + tolerance
    }
}
