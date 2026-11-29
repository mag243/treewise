import AppKit

/// A row of a history's list (ADR 0153): a commit's first line above who made it, when,
/// and its short hash, or a line of its own, as a rename's band.
@MainActor
final class HistoryCommitCell: NSTableCellView {
    private static let sidePadding: CGFloat = 10
    private static let lineSpacing: CGFloat = 1

    /// The second line, which follows the row's selection as the title does.
    private var detailField: NSTextField?

    override var backgroundStyle: NSView.BackgroundStyle {
        didSet {
            detailField?.textColor =
                backgroundStyle == .emphasized
                ? .alternateSelectedControlTextColor : .secondaryLabelColor
        }
    }

    /// A commit's row, or Uncommitted changes', its title in italics.
    init(title: String, detail: String, isItalic: Bool) {
        super.init(frame: .zero)
        let titleField = Self.label(title, font: .systemFont(ofSize: NSFont.systemFontSize))
        if isItalic {
            titleField.font = NSFontManager.shared.convert(
                titleField.font ?? .systemFont(ofSize: NSFont.systemFontSize),
                toHaveTrait: .italicFontMask)
        }
        let detailField = Self.label(detail, font: .systemFont(ofSize: NSFont.smallSystemFontSize))
        detailField.textColor = .secondaryLabelColor
        textField = titleField
        self.detailField = detailField
        let lines = NSStackView(views: [titleField, detailField])
        lines.orientation = .vertical
        lines.alignment = .leading
        lines.spacing = Self.lineSpacing
        place(lines)
        // Each line as wide as the row, so a long one is cut at the row's side.
        for field in [titleField, detailField] {
            field.widthAnchor.constraint(equalTo: lines.widthAnchor).isActive = true
        }
    }

    /// A line of its own, such as a rename's band or "Reading older commits…".
    init(note: String) {
        super.init(frame: .zero)
        let field = Self.label(note, font: .systemFont(ofSize: NSFont.smallSystemFontSize))
        field.textColor = .secondaryLabelColor
        textField = field
        place(field)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    private func place(_ content: NSView) {
        content.translatesAutoresizingMaskIntoConstraints = false
        addSubview(content)
        NSLayoutConstraint.activate([
            content.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Self.sidePadding),
            content.trailingAnchor.constraint(
                equalTo: trailingAnchor, constant: -Self.sidePadding),
            content.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    private static func label(_ text: String, font: NSFont) -> NSTextField {
        let field = NSTextField(labelWithString: text)
        field.font = font
        field.lineBreakMode = .byTruncatingTail
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return field
    }
}
