import XCTest

/// Whether what belongs apart in a Settings pane also stands apart.
extension UIReviewChecks {
    /// The least room between a checkbox and a pop-up under it: more than between two
    /// checkboxes, so the pop-up does not read as one of them.
    private static let roomUnderCheckbox: CGFloat = 16

    /// A pop-up right under a checkbox in the same column, as close as another checkbox.
    static func crampedPopUps(_ leaves: [Placed]) -> [UIReviewFinding] {
        let shown = leaves.map(\.snapshot).filter { !$0.frame.isEmpty }
        return shown.filter { $0.elementType == .popUpButton }.compactMap { popUp in
            let above = shown.filter {
                $0.frame.maxY <= popUp.frame.minY + tolerance
                    && $0.frame.minX < popUp.frame.maxX && $0.frame.maxX > popUp.frame.minX
            }
            guard let nearest = above.max(by: { $0.frame.maxY < $1.frame.maxY }),
                nearest.elementType == .checkBox
            else { return nil }
            let room = popUp.frame.minY - nearest.frame.maxY
            guard room < roomUnderCheckbox - tolerance else { return nil }
            return finding("crampedPopUp", popUp, "\(room) under \(describe(nearest))")
        }
    }
}
