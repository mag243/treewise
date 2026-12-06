import AppKit

/// Where the parts of a row in the overview's list go, at the width the list gives the row:
/// the approval, the icon, the names one under the other at the width that is left, and
/// the side at the row's end, all on the row's middle. The row's height comes from the same
/// numbers, so a row is as high as its names need.
struct NameReviewRowLayout {
    static let iconSize: CGFloat = 28
    static let approvalWidth: CGFloat = 18
    static let spacing: CGFloat = 8
    static let verticalPadding: CGFloat = 4

    /// Where the names start: after the approval and the icon.
    static let namesStart = approvalWidth + spacing + iconSize + spacing

    /// The width of the row.
    let width: CGFloat
    /// The size of the side, which keeps to its own.
    let side: NSSize
    /// The height of each name, at `namesWidth`.
    let names: [CGFloat]

    /// The width the names get in a row `width` wide beside a side `sideWidth` wide.
    static func namesWidth(in width: CGFloat, sideWidth: CGFloat) -> CGFloat {
        max(0, width - namesStart - spacing - sideWidth)
    }

    var namesWidth: CGFloat { Self.namesWidth(in: width, sideWidth: side.width) }

    /// The height the row needs.
    var height: CGFloat {
        max(Self.iconSize, side.height, names.reduce(0, +)) + 2 * Self.verticalPadding
    }

    /// The frames of the names in a row `rowHeight` high, from the top down.
    func nameFrames(inRowOfHeight rowHeight: CGFloat) -> [NSRect] {
        var top = ((rowHeight - names.reduce(0, +)) / 2).rounded()
        return names.map { height in
            defer { top += height }
            return NSRect(x: Self.namesStart, y: top, width: namesWidth, height: height)
        }
    }

    /// The frame of something `size` large on the row's middle, starting at `start`.
    static func centred(_ size: NSSize, at start: CGFloat, inRowOfHeight rowHeight: CGFloat)
        -> NSRect
    {
        NSRect(
            x: start, y: ((rowHeight - size.height) / 2).rounded(), width: size.width,
            height: size.height)
    }

    /// The frame of the side in a row `rowHeight` high.
    func sideFrame(inRowOfHeight rowHeight: CGFloat) -> NSRect {
        Self.centred(side, at: width - side.width, inRowOfHeight: rowHeight)
    }
}
