import AppKit

/// How high a name in the overview's list is at a width: one line where it fits, and more
/// where it runs on. The list asks it for a row's height and the row for where its names
/// go, so the two agree. It measures with text fields made as the row's own are.
@MainActor
final class NameRowTextMeasure {
    /// What a text in a row is, which decides its font and the field that shows it.
    enum Style: Hashable {
        /// The name a file has.
        case original
        /// The name proposed for it.
        case newName
        /// What stands where no name is proposed.
        case empty
        /// The name as it is edited, in the selected row.
        case field
    }

    private struct Key: Hashable {
        let text: String
        let style: Style
    }

    /// The most texts whose size on one line is kept.
    private static let mostKept = 20_000

    private let label = NSTextField(wrappingLabelWithString: "")
    private let field = NameReviewField.makeField()
    /// The size each text takes on one line.
    private var onOneLine: [Key: NSSize] = [:]

    /// The font of a text in a row.
    static func font(_ style: Style) -> NSFont {
        let font = NSFont.systemFont(ofSize: NSFont.systemFontSize)
        return style == .empty
            ? NSFontManager.shared.convert(font, toHaveTrait: .italicFontMask) : font
    }

    /// The height `text` takes at `width`.
    func height(of text: String, _ style: Style, width: CGFloat) -> CGFloat {
        let key = Key(text: text, style: style)
        let cell = cell(showing: text, style)
        let whole: NSSize
        if let kept = onOneLine[key] {
            whole = kept
        } else {
            let size = cell.cellSize
            whole = NSSize(width: ceil(size.width), height: ceil(size.height))
            if onOneLine.count >= Self.mostKept { onOneLine.removeAll(keepingCapacity: true) }
            onOneLine[key] = whole
        }
        guard whole.width > width, width > 0 else { return whole.height }
        let bounds = NSRect(x: 0, y: 0, width: width, height: .greatestFiniteMagnitude)
        return ceil(cell.cellSize(forBounds: bounds).height)
    }

    private func cell(showing text: String, _ style: Style) -> NSCell {
        let shown = style == .field ? field : label
        // An empty text is as high as a line.
        shown.attributedStringValue = NSAttributedString(
            string: text.isEmpty ? " " : text, attributes: [.font: Self.font(style)])
        return shown.cell ?? NSCell()
    }
}
