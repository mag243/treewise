import AppKit

/// A list in a Settings pane, as the Names tab's Name Patterns has it: a table without a
/// header in the full-width style, in a scroll view with a bezel, as wide as the pane
/// between its margins, as the Add-ons tab's cards are. Every list in Settings is made
/// here, so they look alike; the UI review checks it (ADR 0103).
@MainActor
enum SettingsList {
    /// The width of a list and of what goes with it in a pane: the pane's between its
    /// margins.
    static let width = SettingsWindow.paneSize.width - 2 * SettingsForm.margin

    /// The room between a cell's text and its sides.
    private static let cellPadding: CGFloat = 2

    /// A table's cell with `field` in the middle of its height, which a field alone fills
    /// from the top, against the row above or the headers.
    static func cell(_ field: NSTextField) -> NSTableCellView {
        let cell = NSTableCellView()
        field.translatesAutoresizingMaskIntoConstraints = false
        cell.addSubview(field)
        cell.textField = field
        NSLayoutConstraint.activate([
            field.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
            field.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: cellPadding),
            field.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -cellPadding),
        ])
        return cell
    }

    /// `table`, or an outline, in its scroll view; a sheet gives its own width. A table of
    /// more than one column keeps its header, which says what each is (ADR 0200).
    static func scroll(
        _ table: NSTableView, width: CGFloat = width, height: CGFloat, hasHeader: Bool = false
    ) -> NSScrollView {
        let scroll = plainScroll(table, hasHeader: hasHeader)
        NSLayoutConstraint.activate([
            scroll.widthAnchor.constraint(equalToConstant: width),
            scroll.heightAnchor.constraint(equalToConstant: height),
        ])
        return scroll
    }

    /// The same for a sheet that can be made larger, which gives the width: at least
    /// `height` high, and at most `most`, where the rows end.
    static func growingScroll(
        _ table: NSTableView, height: CGFloat, most: CGFloat? = nil, hasHeader: Bool = false
    ) -> NSScrollView {
        let scroll = plainScroll(table, hasHeader: hasHeader)
        scroll.heightAnchor.constraint(greaterThanOrEqualToConstant: height).isActive = true
        if let most {
            scroll.heightAnchor.constraint(lessThanOrEqualToConstant: most).isActive = true
        }
        return scroll
    }

    private static func plainScroll(_ table: NSTableView, hasHeader: Bool) -> NSScrollView {
        if !hasHeader { table.headerView = nil }
        table.style = .fullWidth
        let scroll = NSScrollView()
        scroll.documentView = table
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.borderType = .bezelBorder
        return scroll
    }

    /// A section's heading, as Name Patterns.
    static func heading(_ title: String) -> NSTextField {
        let heading = NSTextField(labelWithString: title)
        heading.font = .boldSystemFont(ofSize: NSFont.systemFontSize)
        return heading
    }

    /// A heading inside a section, small and grey, as the Add-ons tab's Reading.
    static func subheading(_ title: String) -> NSTextField {
        let label = NSTextField(labelWithString: title)
        label.font = .systemFont(ofSize: NSFont.smallSystemFontSize, weight: .semibold)
        label.textColor = .secondaryLabelColor
        return label
    }

    /// One line of small grey text, as the reason beside a folder.
    static func caption(_ text: String) -> NSTextField {
        let caption = NSTextField(labelWithString: text)
        caption.font = TextStyle.small
        caption.textColor = .secondaryLabelColor
        caption.lineBreakMode = .byTruncatingTail
        return caption
    }

    /// A note in small grey text, as the one under Name Patterns; every note in Settings
    /// has this style.
    static func note(_ text: String, width: CGFloat = width) -> NSTextField {
        let note = NSTextField(wrappingLabelWithString: text)
        note.font = TextStyle.small
        note.textColor = .secondaryLabelColor
        note.preferredMaxLayoutWidth = width
        note.setContentCompressionResistancePriority(.required, for: .vertical)
        return note
    }

    /// A pane of the Settings window's width with `stack` in the middle, a margin from its
    /// top and its bottom, so the pane is as high as what it holds (ADR 0023). With
    /// `fillsHeight` it has the window's own height instead, as a list there takes what
    /// is left.
    static func pane(_ stack: NSStackView, fillsHeight: Bool = false) -> NSView {
        stack.translatesAutoresizingMaskIntoConstraints = false
        let size = SettingsWindow.paneSize
        let pane = NSView(frame: NSRect(origin: .zero, size: size))
        pane.addSubview(stack)
        NSLayoutConstraint.activate([
            pane.widthAnchor.constraint(equalToConstant: size.width),
            stack.topAnchor.constraint(equalTo: pane.topAnchor, constant: SettingsForm.margin),
            stack.centerXAnchor.constraint(equalTo: pane.centerXAnchor),
            stack.bottomAnchor.constraint(
                equalTo: pane.bottomAnchor, constant: -SettingsForm.margin),
        ])
        if fillsHeight {
            pane.heightAnchor.constraint(equalToConstant: size.height).isActive = true
        }
        return pane
    }

    /// Gives `controller`'s pane the height it needs, which the Settings window takes when
    /// the tab shows and at once while it shows (ADR 0023).
    static func fit(_ controller: NSViewController) {
        let size = controller.view.fittingSize
        if controller.preferredContentSize != size { controller.preferredContentSize = size }
    }
}
