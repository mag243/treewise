import AppKit
import TreewiseUI

/// A line of small text in Go to Folder's list: the name of the folders under it, or that
/// there are none.
@MainActor
final class GoToFolderHeading: NSView {
    private static let inset: CGFloat = 12
    private static let room: CGFloat = 5

    private let label: NSTextField

    /// What it says.
    var text: String {
        get { label.stringValue }
        set { label.stringValue = newValue }
    }

    /// The heading of `group`; none for the folder a typed path names.
    convenience init?(_ group: GoToFolderModel.Group) {
        switch group {
        case .here: self.init(text: String(localized: "In This Folder"))
        case .recent: self.init(text: String(localized: "Recent"))
        case .favorite: self.init(text: String(localized: "Favorites"))
        case .other: self.init(text: String(localized: "Other Folders"))
        case .inside(let name): self.init(text: String(localized: "In “\(name)”"))
        case .path: return nil
        }
    }

    init(text: String) {
        label = NSTextField(labelWithString: text)
        super.init(frame: .zero)
        label.font = .systemFont(ofSize: NSFont.smallSystemFontSize, weight: .semibold)
        label.textColor = .secondaryLabelColor
        label.lineBreakMode = .byTruncatingMiddle
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Self.inset),
            label.trailingAnchor.constraint(
                lessThanOrEqualTo: trailingAnchor, constant: -Self.inset),
            label.topAnchor.constraint(equalTo: topAnchor, constant: Self.room),
            label.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -Self.room),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }
}
