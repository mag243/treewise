import AppKit
import TreewiseCore

/// The parts the lists of the window that chooses a folder share (ADR 0204).
@MainActor
enum ChooserList {
    private static let iconSize: CGFloat = 16
    private static let rowSpacing: CGFloat = 6
    private static let leastHeight: CGFloat = 160
    static let dimmed: CGFloat = 0.4

    static func heading(_ text: String) -> NSTextField {
        let heading = NSTextField(labelWithString: text)
        heading.font = .systemFont(ofSize: NSFont.systemFontSize, weight: .semibold)
        heading.textColor = .secondaryLabelColor
        heading.lineBreakMode = .byTruncatingMiddle
        heading.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return heading
    }

    /// `table`, of one column, in a scroll view that takes the room there is.
    static func scroll(_ table: NSTableView, label: String) -> NSScrollView {
        table.addTableColumn(NSTableColumn(identifier: .init("name")))
        table.setAccessibilityLabel(label)
        return SettingsList.growingScroll(table, height: leastHeight)
    }

    /// A row: what stands before it, the item's icon, and its name on one line.
    static func row(_ item: FileItem, leading: NSView? = nil, isDimmed: Bool = false) -> NSView {
        let icon = NSImageView(image: FolderIcon.image(for: item.id))
        icon.imageScaling = .scaleProportionallyUpOrDown
        icon.setAccessibilityElement(false)
        NSLayoutConstraint.activate([
            icon.widthAnchor.constraint(equalToConstant: iconSize),
            icon.heightAnchor.constraint(equalToConstant: iconSize),
        ])
        let name = NSTextField(labelWithString: item.name)
        name.lineBreakMode = .byTruncatingMiddle
        name.toolTip = item.name
        name.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let views: [NSView] = [leading, icon, name].compactMap { $0 }
        for view in views.dropLast() {
            view.setContentHuggingPriority(.required, for: .horizontal)
        }
        let row = NSStackView(views: views)
        row.spacing = rowSpacing
        row.distribution = .fill
        row.alphaValue = isDimmed ? dimmed : 1
        return row
    }
}
