import AppKit
import TreewiseCore

/// The mark at the bottom left of an item's icon that says its git state (ADR 0149): a full
/// dot for modified, a ring for new, a diamond for a conflict, each in its colour, so it
/// does not rest on colour alone. A ring of the list's background sets it off from any
/// icon. An unchanged or ignored item shows none; an ignored one is dimmed instead.
final class GitBadgeView: NSView {
    /// The width of the background's ring, as a share of the badge's side.
    private static let ringShare: CGFloat = 0.14
    /// The width of the new state's ring, as a share of the badge's side.
    private static let strokeShare: CGFloat = 0.2

    /// The state shown; `nil` or ignored hides the badge.
    var state: GitItemState? {
        didSet {
            guard state != oldValue else { return }
            isHidden = !Self.shows(state)
            needsDisplay = true
        }
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        isHidden = true
        setAccessibilityElement(true)
        setAccessibilityRole(.image)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    /// Whether a state shows as a badge.
    static func shows(_ state: GitItemState?) -> Bool {
        state != nil && state != .ignored
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let state, Self.shows(state) else { return }
        let side = min(bounds.width, bounds.height)
        let square = NSRect(
            x: bounds.midX - side / 2, y: bounds.midY - side / 2, width: side, height: side)
        NSColor.controlBackgroundColor.setFill()
        NSBezierPath(ovalIn: square).fill()
        let inner = square.insetBy(dx: side * Self.ringShare, dy: side * Self.ringShare)
        Self.colour(of: state).set()
        switch state {
        case .modified:
            NSBezierPath(ovalIn: inner).fill()
        case .new:
            let width = side * Self.strokeShare
            let ring = NSBezierPath(ovalIn: inner.insetBy(dx: width / 2, dy: width / 2))
            ring.lineWidth = width
            ring.stroke()
        case .conflict:
            let diamond = NSBezierPath()
            diamond.move(to: NSPoint(x: inner.midX, y: inner.minY))
            diamond.line(to: NSPoint(x: inner.maxX, y: inner.midY))
            diamond.line(to: NSPoint(x: inner.midX, y: inner.maxY))
            diamond.line(to: NSPoint(x: inner.minX, y: inner.midY))
            diamond.close()
            diamond.fill()
        case .ignored:
            return
        }
    }

    /// The colour of a state, also of its word in the Git column.
    static func colour(of state: GitItemState) -> NSColor {
        switch state {
        case .modified: .systemOrange
        case .new: .systemGreen
        case .conflict: .systemRed
        case .ignored: .secondaryLabelColor
        }
    }
}
