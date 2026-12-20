import AppKit

/// A bar above a folder's list that offers something, on a light fill of the accent colour:
/// the template bar (ADR 0094) and the filing bar (ADR 0188).
@MainActor
class AccentBar: NSStackView {
    /// The room above and below what the bar holds, and at its end.
    static let padding: CGFloat = 8
    private static let cornerRadius: CGFloat = 8

    init() {
        super.init(frame: .zero)
        edgeInsets = NSEdgeInsets(
            top: Self.padding, left: Self.padding * 2, bottom: Self.padding,
            right: Self.padding)
        wantsLayer = true
        isHidden = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override var wantsUpdateLayer: Bool { true }

    /// A layer's colour does not follow the appearance or the accent colour by itself, so
    /// it is set again whenever AppKit asks the view to update.
    override func updateLayer() {
        layer?.cornerRadius = Self.cornerRadius
        let fill = NSColor.controlAccentColor.withAlphaComponent(Tint.accentFill)
        layer?.backgroundColor = fill.cgColor
    }

    /// Makes `button` the bar's close button.
    static func setUpClose(_ button: NSButton, target: AnyObject, action: Selector) {
        button.image = NSImage(
            systemSymbolName: "xmark.circle.fill",
            accessibilityDescription: String(localized: "Close"))
        button.isBordered = false
        button.target = target
        button.action = action
    }
}
