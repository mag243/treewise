import XCTest

/// A list whose rows alternate their background draws the bands only behind its rows:
/// below the last row, bands of another height than the rows' would run on, out of step
/// with them. XCUITest does not see a band, so the window's picture is looked at.
extension UIReviewTests {
    /// How far from the last row and from the list's bottom the picture is looked at, in
    /// points: clear of a row's rounded corner and of the list's edge.
    private static let bandMargin: CGFloat = 6
    /// How far into the list, from its left, the picture is looked at, in points.
    private static let bandInset: CGFloat = 60
    /// The difference in brightness, of 1, between two points that makes them two colours.
    private static let bandContrast: CGFloat = 0.01

    /// A finding when the space below `list`'s last row in `window` holds more than one
    /// colour, as a band does.
    @MainActor
    func bandsBelowTheLastRow(of list: XCUIElement, in window: XCUIElement) -> [UIReviewFinding] {
        guard let last = list.cells.allElementsBoundByIndex.last(where: \.exists),
            let picture = window.screenshot().image.cgImage(
                forProposedRect: nil, context: nil, hints: nil)
        else { return [] }
        let frame = window.frame
        let scale = CGFloat(picture.width) / frame.width
        let scroll = window.scrollViews.containing(.outline, identifier: nil).firstMatch
        let bottom = (scroll.exists ? scroll.frame.maxY : list.frame.maxY) - Self.bandMargin
        let top = last.frame.maxY + Self.bandMargin
        guard bottom > top else { return [] }
        let bitmap = NSBitmapImageRep(cgImage: picture)
        let x = Int((last.frame.minX + Self.bandInset - frame.minX) * scale)
        let levels = stride(from: top, to: bottom, by: 1).compactMap { y in
            bitmap.colorAt(x: x, y: Int((y - frame.minY) * scale))?
                .usingColorSpace(.deviceRGB)?.brightnessComponent
        }
        guard let lightest = levels.max(), let darkest = levels.min(),
            lightest - darkest > Self.bandContrast
        else { return [] }
        return [
            UIReviewFinding(
                check: "bands", element: "list",
                detail: "bands run on below the last row, out of step with the rows")
        ]
    }
}
