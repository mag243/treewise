import AppKit

/// The layout Treewise's sheets and the panels inside its overview share: the room around
/// their contents, the room between them, and the row of buttons at the foot.
@MainActor
enum SheetLayout {
    /// The room around a sheet's contents.
    static let margin: CGFloat = 20
    /// The room between a sheet's parts.
    static let spacing: CGFloat = 12
    /// A sheet's width; `wideWidth` for one with a table of several columns over a browser
    /// window, which the Settings window is too narrow for.
    static let width: CGFloat = 480
    static let wideWidth: CGFloat = 640
    /// The width a sheet with a list of folders opens with over Settings, the least it has.
    static let listWidth: CGFloat = 560
    static let insets = NSEdgeInsets(top: margin, left: margin, bottom: margin, right: margin)

    /// A column of `views`, with the margin around it and the spacing between them.
    static func column(_ views: [NSView]) -> NSStackView {
        let stack = NSStackView(views: views)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = spacing
        stack.edgeInsets = insets
        return stack
    }

    /// The column of a sheet that can be made larger, at least `width` wide: `full` are as
    /// wide as it allows, and what has no height of its own, as a list, gets the height.
    static func growing(
        _ views: [NSView], full: [NSView], width: CGFloat = listWidth
    ) -> NSStackView {
        let stack = column(views)
        stack.distribution = .fill
        stack.widthAnchor.constraint(greaterThanOrEqualToConstant: width).isActive = true
        for view in full {
            view.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -2 * margin)
                .isActive = true
        }
        return stack
    }

    /// A sheet's title. The start and the end of a file's name in it say most.
    static func title(_ text: String) -> NSTextField {
        let title = NSTextField(labelWithString: text)
        title.font = .preferredFont(forTextStyle: .headline)
        title.lineBreakMode = .byTruncatingMiddle
        title.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return title
    }

    /// Explaining text in a sheet of `width`: small and grey, as every note (ADR 0200).
    static func note(_ text: String, width: CGFloat = width) -> NSTextField {
        SettingsList.note(text, width: width - 2 * margin)
    }

    /// The buttons at a sheet's foot: `leading`, which leave the sheet open, at the start;
    /// at the end `other`, a second choice, then Cancel, on Escape, and the default button,
    /// on Return (ADR 0200).
    static func buttonRow(
        leading: [NSView] = [], other: NSButton? = nil, cancel: NSButton?, confirm: NSButton
    ) -> NSStackView {
        cancel?.keyEquivalent = "\u{1b}"
        confirm.keyEquivalent = "\r"
        return endToEnd(leading, [other, cancel, confirm].compactMap { $0 })
    }

    /// A row with `leading` at its start and `trailing` at its end. A spacer between them
    /// takes the room, as a stack view's own areas leave open where the first ones stand.
    static func endToEnd(_ leading: [NSView], _ trailing: [NSView]) -> NSStackView {
        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow - 1, for: .horizontal)
        spacer.setContentCompressionResistancePriority(.defaultLow - 1, for: .horizontal)
        let row = NSStackView(views: leading + [spacer] + trailing)
        row.distribution = .fill
        // A sheet made larger leaves the row as high as its buttons.
        row.setHuggingPriority(.defaultHigh, for: .vertical)
        return row
    }
}
