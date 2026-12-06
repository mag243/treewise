import AppKit
import TreewiseCore

/// The item of a file in the outline.
@MainActor
final class NameReviewRowItem: NSObject {
    let id: FileItem.ID

    init(id: FileItem.ID) {
        self.id = id
    }
}

/// The item of the group of names that already fit.
@MainActor
final class NameReviewFittingGroup: NSObject {
    var title = ""
}

/// The row of the group of names that already fit: a button that opens and closes it.
@MainActor
final class NameReviewFittingGroupView: NSTableCellView {
    private let label: ClosureButton

    init(toggle: @escaping @MainActor () -> Void) {
        label = ClosureButton(title: "", run: toggle)
        super.init(frame: .zero)
        label.isBordered = false
        label.font = .preferredFont(forTextStyle: .caption1)
        label.contentTintColor = .secondaryLabelColor
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    func show(_ title: String) {
        label.title = title
    }
}
