import AppKit
import TreewiseCore
import TreewiseUI

/// The marks on an item's icon in the list, the icon view and the sidebar: git's badge at its
/// bottom left (ADR 0149), and at its bottom right the folder's, for its template or its pattern
/// (ADR 0195, ADR 0206). The whole icon has
/// one tooltip that says what they mean, and VoiceOver reads the same words at each.
@MainActor
final class IconMarkViews {
    /// A mark's side on a row's icon.
    static let rowSide: CGFloat = 9
    /// A mark's side on a tile's icon.
    static let tileSide: CGFloat = 16
    /// How much an icon shows of an item git ignores.
    private static let ignoredAlpha: CGFloat = 0.45
    /// How far a mark reaches past the icon's corner.
    private static let overhang: CGFloat = 2

    private let git = GitBadgeView()
    private let folder = FolderMarkView()
    private weak var icon: NSImageView?

    /// Puts the marks on `icon`, each `side` points wide, in `container`.
    func place(on icon: NSImageView, side: CGFloat, in container: NSView) {
        self.icon = icon
        for mark in [git, folder] as [NSView] {
            mark.translatesAutoresizingMaskIntoConstraints = false
            container.addSubview(mark, positioned: .above, relativeTo: icon)
            NSLayoutConstraint.activate([
                mark.bottomAnchor.constraint(equalTo: icon.bottomAnchor, constant: Self.overhang),
                mark.widthAnchor.constraint(equalToConstant: side),
                mark.heightAnchor.constraint(equalToConstant: side),
            ])
        }
        NSLayoutConstraint.activate([
            git.leadingAnchor.constraint(equalTo: icon.leadingAnchor, constant: -Self.overhang),
            folder.trailingAnchor.constraint(
                equalTo: icon.trailingAnchor, constant: Self.overhang),
        ])
    }

    /// Shows `marks`, an ignored item's icon dimmed.
    func show(_ marks: IconMarks) {
        let locale = Locale.autoupdatingCurrent
        git.state = marks.git
        git.setAccessibilityLabel(marks.gitText(locale: locale))
        folder.kind = marks.folder?.shows
        folder.setAccessibilityLabel(marks.folderText(locale: locale))
        let text = marks.text(locale: locale)
        for view in [icon, git, folder] as [NSView?] { view?.toolTip = text }
        icon?.alphaValue = marks.git == .ignored ? Self.ignoredAlpha : 1
    }
}
