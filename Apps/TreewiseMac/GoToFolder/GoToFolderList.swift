import AppKit
import TreewiseCore
import TreewiseUI

/// The folders Go to Folder found, under their headings, for its panel and for the window
/// that chooses a folder (ADR 0204, 0205). It follows the model and is as high as its rows.
@MainActor
final class GoToFolderList: NSStackView {
    private static let inset: CGFloat = 10
    private static let bottom: CGFloat = 12

    /// Called with a row clicked, and the click unless VoiceOver pressed it.
    var onClick: (GoToFolderModel.Row, NSEvent?) -> Void = { _, _ in }
    /// Called when other rows show, which changes the height.
    var onChange: () -> Void = {}

    private let model: GoToFolderModel
    private var rowViews: [GoToFolderRowView] = []
    private var shownRows: [GoToFolderModel.Row]?
    private var shownQuery: FolderQuery?

    init(model: GoToFolderModel) {
        self.model = model
        super.init(frame: .zero)
        orientation = .vertical
        alignment = .leading
        spacing = 0
        edgeInsets = NSEdgeInsets(
            top: 0, left: Self.inset, bottom: Self.bottom, right: Self.inset)
        setAccessibilityIdentifier("goToFolderList")
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    /// Shows the model's rows from now on.
    func follow() { Observing.follow(self) { $0.update() } }

    /// The view of the row that is marked.
    var markedView: NSView? {
        model.marked.flatMap { rowViews.indices.contains($0) ? rowViews[$0] : nil }
    }

    private func update() {
        let (rows, marked) = (model.rows, model.marked)
        if rows != shownRows || model.query != shownQuery || model.foundNothing {
            shownRows = rows
            shownQuery = model.query
            rebuild(rows)
        }
        for (index, view) in rowViews.enumerated() { view.isMarked = index == marked }
        onChange()
    }

    private func rebuild(_ rows: [GoToFolderModel.Row]) {
        rowViews = rows.map { row in
            GoToFolderRowView(row: row, query: model.query) { [weak self] event in
                self?.onClick(row, event)
            }
        }
        var views: [NSView] = []
        var group: GoToFolderModel.Group?
        for (row, view) in zip(rows, rowViews) {
            if row.group != group, let heading = GoToFolderHeading(row.group) {
                views.append(heading)
            }
            group = row.group
            views.append(view)
        }
        if model.foundNothing {
            let typed = ShortName.text(model.text.trimmingCharacters(in: .whitespaces))
            views = [GoToFolderHeading(text: String(localized: "No folder for “\(typed)”"))]
        }
        setViews(views, in: .top)
        isHidden = views.isEmpty
        for view in views {
            view.widthAnchor.constraint(equalTo: widthAnchor, constant: -2 * Self.inset)
                .isActive = true
        }
    }
}
