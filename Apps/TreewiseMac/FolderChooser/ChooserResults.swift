import AppKit
import TreewiseUI

/// What the field finds, over the lists of the window that chooses a folder (ADR 0204). A
/// click marks a folder, a double-click takes it.
@MainActor
final class ChooserResults: NSBox {
    private static let radius: CGFloat = 10
    private static let topRoom: CGFloat = 6

    /// Called when a folder is taken.
    var choose: () -> Void = {}

    private let model: FolderChooserModel
    private let list: GoToFolderList
    private let scroll = NSScrollView()

    init(model: FolderChooserModel) {
        self.model = model
        list = GoToFolderList(model: model.field)
        super.init(frame: .zero)
        boxType = .custom
        cornerRadius = Self.radius
        borderColor = .separatorColor
        fillColor = .controlBackgroundColor
        contentViewMargins = .zero
        titlePosition = .noTitle
        shadow = NSShadow()
        shadow?.shadowBlurRadius = Self.radius
        shadow?.shadowOffset = NSSize(width: 0, height: -2)
        isHidden = true
        list.translatesAutoresizingMaskIntoConstraints = false
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        let document = FlippedView()
        document.translatesAutoresizingMaskIntoConstraints = false
        document.addSubview(list)
        scroll.documentView = document
        addSubview(scroll)
        let asHighAsRows = scroll.heightAnchor.constraint(equalTo: document.heightAnchor)
        asHighAsRows.priority = .defaultLow
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: topAnchor, constant: 1),
            scroll.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 1),
            scroll.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -1),
            scroll.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -1),
            document.widthAnchor.constraint(equalTo: scroll.contentView.widthAnchor),
            list.topAnchor.constraint(equalTo: document.topAnchor, constant: Self.topRoom),
            list.leadingAnchor.constraint(equalTo: document.leadingAnchor),
            list.trailingAnchor.constraint(equalTo: document.trailingAnchor),
            list.bottomAnchor.constraint(equalTo: document.bottomAnchor), asHighAsRows,
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    /// Whether the list is open with folders, or with that there are none.
    var isShown: Bool {
        model.isFieldOpen && (!model.field.rows.isEmpty || model.field.foundNothing)
    }

    /// Shows what the field finds from now on, while its list is open.
    func follow() {
        list.onClick = { [weak self] row, event in
            guard let self else { return }
            model.field.mark(row.id)
            if event?.clickCount ?? 2 > 1 { choose() }
        }
        list.onChange = { [weak self] in
            guard let self, let marked = list.markedView else { return }
            layoutSubtreeIfNeeded()
            marked.scrollToVisible(marked.bounds)
        }
        list.follow()
        Observing.follow(self) { box in
            box.isHidden = !box.isShown
        }
    }
}
