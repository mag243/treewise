import AppKit

/// The outline of the overview, which hands its keys to the overview before its own.
@MainActor
final class NameReviewOutline: NSOutlineView {
    var keys: (NSEvent) -> Bool = { _ in false }
    /// Runs when the user lets go of the window's edge.
    var liveResizeEnded: () -> Void = {}

    override func viewDidEndLiveResize() {
        super.viewDidEndLiveResize()
        liveResizeEnded()
    }

    override func keyDown(with event: NSEvent) {
        if !keys(event) { super.keyDown(with: event) }
    }

    /// The alternating bands behind the rows only: below the last row AppKit runs them on
    /// at its own row height, out of step with rows of two lines, so that space stays plain.
    override func drawBackground(inClipRect clipRect: NSRect) {
        let rowsEnd = numberOfRows > 0 ? rect(ofRow: numberOfRows - 1).maxY : bounds.minY
        var rows = clipRect
        rows.size.height = max(0, min(clipRect.maxY, rowsEnd) - clipRect.minY)
        if rows.height > 0 {
            NSGraphicsContext.saveGraphicsState()
            rows.clip()
            super.drawBackground(inClipRect: rows)
            NSGraphicsContext.restoreGraphicsState()
        }
        let below = NSRect(
            x: clipRect.minX, y: max(clipRect.minY, rowsEnd), width: clipRect.width,
            height: max(0, clipRect.maxY - max(clipRect.minY, rowsEnd)))
        guard below.height > 0 else { return }
        (NSColor.alternatingContentBackgroundColors.first ?? backgroundColor).setFill()
        below.fill()
    }
}
