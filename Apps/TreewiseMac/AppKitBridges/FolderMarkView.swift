import AppKit
import TreewiseUI

/// The mark at the bottom right of a folder's icon: a grey square with two lines, as a name in
/// a list, for one with a name pattern (ADR 0195), and with a tree, one box over two, for one
/// that follows a template (ADR 0206). It is as large as
/// git's badge, with the same ring of the list's background, and square and grey where that
/// one is round and coloured.
final class FolderMarkView: NSView {
    /// How dark the grey is in a light window, and how light in a dark one.
    private static let grey = NSColor(name: nil) { appearance in
        let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        return NSColor(
            white: isDark ? FolderMarkPicture.grey.dark : FolderMarkPicture.grey.light, alpha: 1)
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
        let outer = side * FolderMarkPicture.outerRadiusShare
        NSBezierPath(roundedRect: bounds, xRadius: outer, yRadius: outer).fill()
        let square = bounds.insetBy(
            dx: side * FolderMarkPicture.ringShare, dy: side * FolderMarkPicture.ringShare)
        let radius = square.width * FolderMarkPicture.radiusShare
        Self.grey.setFill()
        NSBezierPath(roundedRect: square, xRadius: radius, yRadius: radius).fill()
        NSColor.controlBackgroundColor.setFill()
        for part in FolderMarkPicture.parts(of: kind ?? .pattern) {
            NSRect(
                x: square.minX + square.width * part.minX,
                y: square.minY + square.height * part.minY,
                width: square.width * part.width, height: square.height * part.height
            ).fill()
        }
    }
}
