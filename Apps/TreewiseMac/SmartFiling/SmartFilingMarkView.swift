import AppKit
import TreewiseModuleInterface

/// The mark before a file's name that says a proposal is ready (ADR 0188): a full dot for
/// one folder, a ring for one of three.
@MainActor
final class SmartFilingMarkView: NSView {
    /// The mark's side.
    static let side: CGFloat = 8
    private static let ringWidth: CGFloat = 1.5

    /// How sure the proposal is; nil hides the mark.
    var sureness: SmartFilingSureness? {
        didSet {
            isHidden = sureness == nil
            guard sureness != oldValue else { return }
            let text: String? =
                switch sureness {
                case .ofOne: String(localized: "Treewise knows where this file belongs")
                case .ofOneOfThree: String(localized: "Choose a folder for this file")
                case .ofNone, nil: nil
                }
            toolTip = text
            setAccessibilityElement(text != nil)
            setAccessibilityRole(.image)
            setAccessibilityLabel(text)
            needsDisplay = true
        }
    }

    /// Whether the row is selected on the accent colour, where the mark shows in white.
    var isEmphasized = false {
        didSet { if isEmphasized != oldValue { needsDisplay = true } }
    }

    override var intrinsicContentSize: NSSize { NSSize(width: Self.side, height: Self.side) }

    override func draw(_ dirtyRect: NSRect) {
        let color: NSColor =
            isEmphasized ? .alternateSelectedControlTextColor : .controlAccentColor
        switch sureness {
        case .ofOne:
            color.setFill()
            NSBezierPath(ovalIn: bounds).fill()
        case .ofOneOfThree:
            color.setStroke()
            let inset = Self.ringWidth / 2
            let ring = NSBezierPath(ovalIn: bounds.insetBy(dx: inset, dy: inset))
            ring.lineWidth = Self.ringWidth
            ring.stroke()
        case .ofNone, nil:
            break
        }
    }
}
