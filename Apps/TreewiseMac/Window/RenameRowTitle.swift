import AppKit
import TreewiseUI

/// The title of a year's checkbox in Rename in All Years…: the year, the old name and the
/// new one. macOS cuts the end of a checkbox's title, whatever it is asked, so long names
/// are shortened here, in their middle (ADR 0200).
@MainActor
struct RenameRowTitle {
    /// What a row takes beside its title: the list's edges and room, the checkbox, and the
    /// scroller of a Mac that always shows it.
    private static let beside: CGFloat =
        SheetLayout.spacing + 24
        + NSScroller.scrollerWidth(for: .regular, scrollerStyle: .legacy)
    private static let font = NSFont.systemFont(ofSize: NSFont.systemFontSize)

    let label: String
    let old: String
    let new: String

    /// The title with both names whole.
    var whole: String { text(old, new) }

    /// The title for a list of `width`.
    func short(in width: CGFloat) -> String {
        let room = width - Self.beside - Self.width(of: text("", ""))
        let names = ShortName.pair(old, new, room: room, width: Self.width)
        return text(names.old, names.new)
    }

    private func text(_ old: String, _ new: String) -> String {
        "\(label)   \(old)  →  \(new)"
    }

    private static func width(of text: String) -> Double {
        (text as NSString).size(withAttributes: [.font: font]).width
    }
}
