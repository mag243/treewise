import AppKit
import TreewiseCore

/// A row of Settings › Commands (ADR 0155): its views, and at its end an orange dot when the
/// command's text came from outside this Mac, white on a selected row so it stays seen.
@MainActor
final class CommandRow: NSStackView {
    private static let dotSize: CGFloat = 8

    private let dot = NSImageView()

    /// Set by the table on the row's view; a selected row is drawn in the accent colour.
    @objc var backgroundStyle: NSView.BackgroundStyle = .normal {
        didSet { tint() }
    }

    /// Marks the row when `standing` says its text came from outside this Mac.
    func showsOutside(_ standing: ApprovedCommands.Standing) {
        let tip: String? =
            switch standing {
            case .approved: nil
            case .changed: String(localized: "Changed outside this Mac")
            case .new: String(localized: "Added outside this Mac")
            }
        dot.image = NSImage(systemSymbolName: "circle.fill", accessibilityDescription: tip)
        dot.symbolConfiguration = .init(pointSize: Self.dotSize, weight: .regular)
        dot.toolTip = tip
        dot.isHidden = tip == nil
        dot.setAccessibilityElement(tip != nil)
        if dot.superview == nil {
            let space = NSView()
            space.setContentHuggingPriority(.defaultLow, for: .horizontal)
            addArrangedSubview(space)
            addArrangedSubview(dot)
        }
        tint()
    }

    private func tint() {
        dot.contentTintColor = backgroundStyle == .emphasized ? .white : .systemOrange
    }
}
