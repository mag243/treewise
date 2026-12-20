import AppKit

/// A line of the filing bar: its strong parts in bold, and a shorter text where the whole
/// does not fit (ADR 0186).
@MainActor
final class FilingLabel: NSTextField {
    private var whole = NSAttributedString()
    private var short: NSAttributedString?

    init() {
        super.init(frame: .zero)
        isEditable = false
        isSelectable = false
        isBordered = false
        drawsBackground = false
        lineBreakMode = .byTruncatingTail
        setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    /// Shows `text`, or `short` where it does not fit.
    func show(_ text: AttributedString, orShort short: AttributedString? = nil) {
        whole = Self.styled(text)
        self.short = short.map { Self.styled($0) }
        attributedStringValue = whole
        needsLayout = true
    }

    override func layout() {
        super.layout()
        guard let short else { return }
        let fitting = whole.size().width <= bounds.width ? whole : short
        if attributedStringValue != fitting { attributedStringValue = fitting }
    }

    /// `text` in the system font, its strong parts in bold.
    static func styled(_ text: AttributedString, size: CGFloat = NSFont.systemFontSize)
        -> NSAttributedString
    {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byTruncatingTail
        let result = NSMutableAttributedString()
        for run in text.runs {
            let isStrong = run.inlinePresentationIntent?.contains(.stronglyEmphasized) == true
            result.append(
                NSAttributedString(
                    string: String(text[run.range].characters),
                    attributes: [
                        .font: isStrong
                            ? NSFont.boldSystemFont(ofSize: size) : .systemFont(ofSize: size),
                        .foregroundColor: NSColor.labelColor, .paragraphStyle: paragraph,
                    ]))
        }
        return result
    }
}
