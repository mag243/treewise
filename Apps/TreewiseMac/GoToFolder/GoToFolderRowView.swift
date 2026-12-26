import AppKit
import TreewiseCore
import TreewiseUI

/// A folder in Go to Folder's list: its icon, its name, and where it is small below that,
/// with the pieces typed marked in both. What a click does is for its list to say.
@MainActor
final class GoToFolderRowView: NSView {
    private static let height: CGFloat = 46
    private static let inset: CGFloat = 12
    private static let iconSize: CGFloat = 30
    private static let iconRoom: CGFloat = 12
    private static let cornerRadius: CGFloat = 12
    private static let nameSize: CGFloat = 14
    private static let separator = " ▸ "

    private let click: (NSEvent?) -> Void
    private let returnKey = NSTextField(labelWithString: "↩")
    private let name: NSTextField
    private let way: NSTextField
    /// The folder it shows.
    let row: GoToFolderModel.Row

    /// Whether Return opens this folder.
    var isMarked = false {
        didSet {
            guard isMarked != oldValue else { return }
            returnKey.isHidden = !isMarked
            setAccessibilitySelected(isMarked)
            needsDisplay = true
        }
    }

    init(row: GoToFolderModel.Row, query: FolderQuery, click: @escaping (NSEvent?) -> Void) {
        self.click = click
        self.row = row
        let place = row.above.joined(separator: Self.separator)
        name = Self.label(font: .systemFont(ofSize: Self.nameSize, weight: .medium))
        way = Self.label(font: TextStyle.small)
        super.init(frame: .zero)
        mark(query)
        let icon = NSImageView(image: FolderIcon.image(for: row.id))
        icon.imageScaling = .scaleProportionallyUpOrDown
        let words = NSStackView(views: place.isEmpty ? [name] : [name, way])
        words.orientation = .vertical
        words.alignment = .leading
        words.spacing = 1
        returnKey.textColor = .secondaryLabelColor
        returnKey.isHidden = true
        returnKey.setContentHuggingPriority(.required, for: .horizontal)
        returnKey.setContentCompressionResistancePriority(.required, for: .horizontal)
        let line = NSStackView(views: [icon, words, returnKey])
        line.spacing = Self.iconRoom
        line.distribution = .fill
        words.setHuggingPriority(.defaultLow, for: .horizontal)
        line.translatesAutoresizingMaskIntoConstraints = false
        addSubview(line)
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: Self.height),
            icon.widthAnchor.constraint(equalToConstant: Self.iconSize),
            icon.heightAnchor.constraint(equalToConstant: Self.iconSize),
            line.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Self.inset),
            line.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Self.inset),
            line.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        toolTip = (row.above + [row.name]).joined(separator: Self.separator)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityIdentifier("goToFolderRow")
        setAccessibilityLabel(place.isEmpty ? row.name : "\(row.name), \(place)")
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    /// Puts the pieces typed on the colour of found text.
    func mark(_ query: FolderQuery) {
        Self.show(row.name, in: name, color: .labelColor, query: query)
        Self.show(
            row.above.joined(separator: Self.separator), in: way, color: .secondaryLabelColor,
            query: query)
    }

    /// `text` in `label` on one line, its middle left out where it does not fit.
    private static func show(
        _ text: String, in label: NSTextField, color: NSColor, query: FolderQuery
    ) {
        let oneLine = NSMutableParagraphStyle()
        oneLine.lineBreakMode = .byTruncatingMiddle
        let shown = NSMutableAttributedString(
            string: text,
            attributes: [
                .font: label.font ?? .systemFont(ofSize: nameSize), .foregroundColor: color,
                .paragraphStyle: oneLine,
            ])
        for mark in query.marks(in: text) {
            shown.addAttribute(
                .backgroundColor, value: NSColor.findHighlightColor.withAlphaComponent(0.4),
                range: NSRange(mark, in: text))
        }
        if label.attributedStringValue != shown { label.attributedStringValue = shown }
    }

    private static func label(font: NSFont) -> NSTextField {
        let label = NSTextField(labelWithString: "")
        label.font = font
        label.maximumNumberOfLines = 1
        label.lineBreakMode = .byTruncatingMiddle
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return label
    }

    override func draw(_ dirtyRect: NSRect) {
        guard isMarked else { return }
        NSColor.quaternaryLabelColor.setFill()
        NSBezierPath(
            roundedRect: bounds, xRadius: Self.cornerRadius, yRadius: Self.cornerRadius
        ).fill()
    }

    /// A row in a window that does not take the keyboard is clicked at once.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    /// The press is the row's own: what is behind it does not hear of it.
    override func mouseDown(with event: NSEvent) {}

    override func mouseUp(with event: NSEvent) {
        guard bounds.contains(convert(event.locationInWindow, from: nil)) else { return }
        click(event)
    }

    /// The click is the row's own and does not go to its labels.
    override func hitTest(_ point: NSPoint) -> NSView? {
        super.hitTest(point) == nil ? nil : self
    }

    override func accessibilityPerformPress() -> Bool {
        click(nil)
        return true
    }
}
