import AppKit

/// A line of the filing bar: its strong parts in bold, and a shorter text where the whole
/// does not fit (ADR 0186).
@MainActor
final class SmartFilingLabel: NSTextField {
    private var whole = NSAttributedString()
    private var short: NSAttributedString?
    /// Told whether the short text shows, each time that changes.
    var onShortChange: ((Bool) -> Void)?
    private var showsShort = false
    /// The room AppKit keeps at both ends of a label's text.
    private static let edges: CGFloat = 4
    /// How much a text may be wider than the label and still count as fitting, as widths
    /// are rounded to whole points.
    private static let tolerance: CGFloat = 1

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
        showsShort = false
        invalidateIntrinsicContentSize()
        needsLayout = true
    }

    /// As wide as the whole text, also while the short one shows, so the label takes the
    /// room for the whole when there is room again.
    override var intrinsicContentSize: NSSize {
        var size = super.intrinsicContentSize
        if short != nil { size.width = max(size.width, ceil(whole.size().width) + Self.edges) }
        return size
    }

    override func layout() {
        super.layout()
        guard let short else { return }
        let isShort = whole.size().width + Self.edges > bounds.width + Self.tolerance
        let fitting = isShort ? short : whole
        if attributedStringValue != fitting { attributedStringValue = fitting }
        if isShort != showsShort {
            showsShort = isShort
            onShortChange?(isShort)
        }
    }

    /// `text` in the system font, its strong parts in bold.
    private static func styled(_ text: AttributedString) -> NSAttributedString {
        let size = NSFont.systemFontSize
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
