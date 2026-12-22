import AppKit

/// The mark at the bottom right of a folder's icon that says the folder has a name pattern of
/// its own (ADR 0195): a grey square with two lines, as a name in a list. It is as large as
/// git's badge, with the same ring of the list's background, and square and grey where that
/// one is round and coloured.
final class PatternMarkView: NSView {
    // Shares of the mark's side.
    private static let ringShare: CGFloat = 0.12
    private static let outerRadiusShare: CGFloat = 0.28
    // Shares of the grey square's side.
    private static let radiusShare: CGFloat = 0.24
    private static let lineHeight: CGFloat = 0.16
    private static let lineStart: CGFloat = 0.2
    /// Each line's distance from the square's top and its length.
    private static let lines: [(top: CGFloat, length: CGFloat)] = [(0.28, 0.6), (0.58, 0.38)]
    /// How dark the grey is in a light window, and how light in a dark one.
    private static let grey = NSColor(name: nil) { appearance in
        let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        return NSColor(white: isDark ? 0.71 : 0.49, alpha: 1)
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        isHidden = true
        setAccessibilityElement(true)
        setAccessibilityRole(.image)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    /// The lines are laid out from the top.
    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        let side = min(bounds.width, bounds.height)
        NSColor.controlBackgroundColor.setFill()
        let outer = side * Self.outerRadiusShare
        NSBezierPath(roundedRect: bounds, xRadius: outer, yRadius: outer).fill()
        let square = bounds.insetBy(dx: side * Self.ringShare, dy: side * Self.ringShare)
        let radius = square.width * Self.radiusShare
        Self.grey.setFill()
        NSBezierPath(roundedRect: square, xRadius: radius, yRadius: radius).fill()
        NSColor.controlBackgroundColor.setFill()
        for line in Self.lines {
            NSRect(
                x: square.minX + square.width * Self.lineStart,
                y: square.minY + square.height * line.top,
                width: square.width * line.length, height: square.height * Self.lineHeight
            ).fill()
        }
    }
}
