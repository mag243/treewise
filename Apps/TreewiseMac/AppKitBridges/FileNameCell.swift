import AppKit
import TreewiseCore
import TreewiseModuleInterface

/// The list's name cell: the name runs up to the cloud status of a file in
/// the cloud, and up to the cell's end for any other (ADR 0051). Its icon shows the
/// item's git state (ADR 0149).
final class FileNameCell: NSTableCellView {
    private static let spacing: CGFloat = 4
    /// The side of the git badge on a row's icon.
    private static let badgeSide: CGFloat = 9

    private let cloudStatus = CloudStatusView()
    private let gitBadge = GitBadgeView()
    private let smartFilingMark = SmartFilingMarkView()
    private var iconToName: NSLayoutConstraint?
    private var nameToEnd: NSLayoutConstraint?
    private var nameToStatus: NSLayoutConstraint?

    /// Shows the file's cloud status; see `CloudStatusView`.
    func showCloudStatus(isOnlyOnline: Bool, download: Double?) {
        cloudStatus.show(isOnlyOnline: isOnlyOnline, download: download)
        // Deactivated first, so the two never hold at once.
        nameToEnd?.isActive = false
        nameToStatus?.isActive = false
        let shows = isOnlyOnline || download != nil
        (shows ? nameToStatus : nameToEnd)?.isActive = true
    }

    /// Shows the item's git state on its icon: a badge, or the icon dimmed when ignored.
    func showGitState(_ state: GitItemState?) {
        gitBadge.state = state
        imageView?.alphaValue = GitIconLook.alpha(for: state)
    }

    /// Marks a file Treewise has a proposal for (ADR 0188). With `keepsRoom` the name
    /// leaves room for a mark, also where there is none.
    func showSmartFiling(_ sureness: SmartFilingSureness?, keepsRoom: Bool) {
        smartFilingMark.sureness = sureness
        smartFilingMark.isHidden = sureness == nil
        let room = keepsRoom ? SmartFilingMarkView.side + ListMetrics.iconSpacing : 0
        iconToName?.constant = ListMetrics.iconSpacing + room
    }

    override var backgroundStyle: NSView.BackgroundStyle {
        didSet { smartFilingMark.isEmphasized = backgroundStyle == .emphasized }
    }

    /// Lays out the name after the icon, with the filing mark between them.
    func placeSmartFilingMark(between icon: NSImageView, and name: NSTextField) {
        smartFilingMark.isHidden = true
        smartFilingMark.translatesAutoresizingMaskIntoConstraints = false
        addSubview(smartFilingMark)
        iconToName = name.leadingAnchor.constraint(
            equalTo: icon.trailingAnchor, constant: ListMetrics.iconSpacing)
        iconToName?.isActive = true
        NSLayoutConstraint.activate([
            smartFilingMark.leadingAnchor.constraint(
                equalTo: icon.trailingAnchor, constant: ListMetrics.iconSpacing),
            smartFilingMark.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    /// Puts the git badge on the row's icon.
    func placeGitBadge(on icon: NSImageView) {
        GitIconLook.place(gitBadge, on: icon, side: Self.badgeSide, in: self)
    }

    /// Lays out the status at the cell's end, `padding` from it, and `name` before it.
    func placeCloudStatus(after name: NSTextField, padding: CGFloat) {
        addSubview(cloudStatus)
        nameToEnd = name.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -padding)
        nameToStatus = name.trailingAnchor.constraint(
            equalTo: cloudStatus.leadingAnchor, constant: -Self.spacing)
        nameToEnd?.isActive = true
        NSLayoutConstraint.activate([
            cloudStatus.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -padding),
            cloudStatus.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }
}
