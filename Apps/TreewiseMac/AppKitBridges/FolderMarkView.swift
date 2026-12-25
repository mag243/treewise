import AppKit
import TreewiseUI

/// The mark at the bottom right of a folder's icon: a grey square with two lines, as a name in
/// a list, for one with a name pattern (ADR 0195), and with a tree, one box over two, for one
/// that follows a template (ADR 0206). It is as large as
/// git's badge, with the same ring of the list's background, and square and grey where that
/// one is round and coloured.
final class FolderMarkView: NSView {
    // Shares of the mark's side.
    private static let ringShare: CGFloat = 0.12
    private static let outerRadiusShare: CGFloat = 0.28
    // Shares of the grey square's side.
    private static let radiusShare: CGFloat = 0.24
    private static let lineHeight: CGFloat = 0.16
    private static let lineStart: CGFloat = 0.2
    /// Each line's distance from the square's top and its length.
    private static let lines: [(top: CGFloat, length: CGFloat)] = [(0.28, 0.6), (0.58, 0.38)]
    private static let lineParts = lines.map {
        NSRect(x: lineStart, y: $0.top, width: $0.length, height: lineHeight)
    }
    /// The tree: a box over two, each from the square's top left corner. In sevenths, as the
    /// square is seven pixels wide in a row on a plain screen; lines between the boxes would
    /// run together there.
    private static let tree: [NSRect] = [
        NSRect(x: 2.0 / 7, y: 1.0 / 7, width: 3.0 / 7, height: 2.0 / 7),
        NSRect(x: 1.0 / 7, y: 4.0 / 7, width: 2.0 / 7, height: 2.0 / 7),
        NSRect(x: 4.0 / 7, y: 4.0 / 7, width: 2.0 / 7, height: 2.0 / 7),
    ]
    /// How dark the grey is in a light window, and how light in a dark one.
    private static let grey = NSColor(name: nil) { appearance in
        let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        return NSColor(white: isDark ? 0.71 : 0.49, alpha: 1)
    }

    /// What the mark says; nil hides it.
    var kind: FolderMark.Kind? {
        didSet {
            guard kind != oldValue else { return }
            isHidden = kind == nil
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

    /// The lines and the tree are laid out from the top.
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
        for part in kind == .template ? Self.tree : Self.lineParts {
            NSRect(
                x: square.minX + square.width * part.minX,
                y: square.minY + square.height * part.minY,
                width: square.width * part.width, height: square.height * part.height
            ).fill()
        }
    }
}
