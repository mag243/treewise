import AppKit

extension NSAttributedString.Key {
    /// The colour a diff's line is filled with across the whole width (ADR 0153).
    static let diffLineBackground = NSAttributedString.Key("TreewiseDiffLineBackground")
}

/// Draws a diff line's colour across the whole width of the text, as `git diff` in a
/// terminal and the git apps do, not only behind its characters, which
/// `.backgroundColor` would.
@MainActor
final class DiffLayoutManager: NSLayoutManager {
    override func drawBackground(forGlyphRange glyphsToShow: NSRange, at origin: NSPoint) {
        super.drawBackground(forGlyphRange: glyphsToShow, at: origin)
        guard let storage = textStorage else { return }
        let characters = characterRange(forGlyphRange: glyphsToShow, actualGlyphRange: nil)
        storage.enumerateAttribute(.diffLineBackground, in: characters) { value, range, _ in
            guard let color = value as? NSColor else { return }
            color.setFill()
            let glyphs = glyphRange(forCharacterRange: range, actualCharacterRange: nil)
            enumerateLineFragments(forGlyphRange: glyphs) { rect, _, _, _, _ in
                rect.offsetBy(dx: origin.x, dy: origin.y).fill()
            }
        }
    }
}
