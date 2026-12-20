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
    private let filingMark = FilingMarkView()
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
    func showFiling(_ sureness: FilingSureness?, keepsRoom: Bool) {
        filingMark.sureness = sureness
        filingMark.isHidden = sureness == nil
        let room = keepsRoom ? FilingMarkView.side + ListMetrics.iconSpacing : 0
        iconToName?.constant = ListMetrics.iconSpacing + room
    }

    override var backgroundStyle: NSView.BackgroundStyle {
        didSet { filingMark.isEmphasized = backgroundStyle == .emphasized }
    }

    /// Lays out the name after the icon, with the filing mark between them.
    func placeFilingMark(between icon: NSImageView, and name: NSTextField) {
        filingMark.isHidden = true
        filingMark.translatesAutoresizingMaskIntoConstraints = false
        addSubview(filingMark)
        iconToName = name.leadingAnchor.constraint(
            equalTo: icon.trailingAnchor, constant: ListMetrics.iconSpacing)
        iconToName?.isActive = true
        NSLayoutConstraint.activate([
            filingMark.leadingAnchor.constraint(
                equalTo: icon.trailingAnchor, constant: ListMetrics.iconSpacing),
            filingMark.centerYAnchor.constraint(equalTo: centerYAnchor),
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
