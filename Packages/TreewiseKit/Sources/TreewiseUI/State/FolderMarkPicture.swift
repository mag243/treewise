import CoreGraphics

/// The measures of the mark on a folder's icon, for both apps (ADR 0195, ADR 0206, ADR 0210): a
/// grey square with two lines, as a name in a list, for a name pattern, and with a tree, one
/// box over two, for a template, with a ring around it that sets it apart from the icon.
public enum FolderMarkPicture {
    // Shares of the mark's side.
    public static let ringShare: CGFloat = 0.12
    public static let outerRadiusShare: CGFloat = 0.28
    /// The corner of the grey square, as a share of its side.
    public static let radiusShare: CGFloat = 0.24
    /// How dark the grey is in light mode, and how light in dark mode.
    public static let grey: (light: CGFloat, dark: CGFloat) = (0.49, 0.71)

    private static let lineHeight: CGFloat = 0.16
    private static let lineStart: CGFloat = 0.2
    /// Each line's distance from the square's top and its length.
    private static let lines: [(top: CGFloat, length: CGFloat)] = [(0.28, 0.6), (0.58, 0.38)]
    private static let lineParts = lines.map {
        CGRect(x: lineStart, y: $0.top, width: $0.length, height: lineHeight)
    }
    /// The tree: a box over two, each from the square's top left corner. In sevenths, as the
    /// square is seven pixels wide in a row on a Mac's plain screen; lines between the boxes
    /// would run together there.
    private static let tree: [CGRect] = [
        CGRect(x: 2.0 / 7, y: 1.0 / 7, width: 3.0 / 7, height: 2.0 / 7),
        CGRect(x: 1.0 / 7, y: 4.0 / 7, width: 2.0 / 7, height: 2.0 / 7),
        CGRect(x: 4.0 / 7, y: 4.0 / 7, width: 2.0 / 7, height: 2.0 / 7),
    ]

    /// The parts of the picture on the grey square, as shares of its side from its top left.
    public static func parts(of kind: FolderMark.Kind) -> [CGRect] {
        kind == .template ? tree : lineParts
    }
}
