import AppKit
import TreewiseUI

/// A folder's name in Smart Filing's lists: its own name, shortened by whole words to the
/// width there is, and small and grey after it the folder above where two have one name.
@MainActor
enum FolderNameText {
    private static let font = NSFont.systemFont(ofSize: NSFont.systemFontSize)
    private static let gap = "  "
    /// What a label or a checkbox's title takes beside its text.
    private static let slack: CGFloat = 6

    static func text(
        _ name: SmartFilingFolderNames.Name, width: CGFloat, color: NSColor = .labelColor
    ) -> NSAttributedString {
        let above = name.above.map {
            NSAttributedString(
                string: gap + ShortName.text($0, most: ShortName.mostInTitle),
                attributes: [
                    .font: TextStyle.small, .foregroundColor: NSColor.secondaryLabelColor,
                ])
        }
        let room = width - slack - (above?.size().width ?? 0)
        let own = ShortName.text(name.own) { text in
            (text as NSString).size(withAttributes: [.font: font]).width <= room
        }
        let whole = NSMutableAttributedString(
            string: own, attributes: [.font: font, .foregroundColor: color])
        if let above { whole.append(above) }
        return whole
    }
}
