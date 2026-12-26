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
    private var headings: [GoToFolderHeading] = []
    private let nothing = GoToFolderHeading(text: "")
    private var widths: [NSLayoutConstraint] = []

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

    /// Shows `rows`; the views of folders that stay are kept, so nothing flickers while
    /// typing and a row being clicked stays under the pointer.
    private func rebuild(_ rows: [GoToFolderModel.Row]) {
        let before = rowViews
        rowViews = rows.map { row in
            if let kept = before.first(where: { $0.row == row }) {
                kept.mark(model.query)
                return kept
            }
            return GoToFolderRowView(row: row, query: model.query) { [weak self] event in
                self?.onClick(row, event)
            }
        }
        show(model.foundNothing ? [nothingFound()] : withHeadings())
    }

    /// The rows, each group under its heading.
    private func withHeadings() -> [NSView] {
        var views: [NSView] = []
        var group: GoToFolderModel.Group?
        for view in rowViews {
            if view.row.group != group, let heading = GoToFolderHeading(view.row.group) {
                views.append(headings.first { $0.text == heading.text } ?? heading)
            }
            group = view.row.group
            views.append(view)
        }
        headings = views.compactMap { $0 as? GoToFolderHeading }
        return views
    }

    private func nothingFound() -> NSView {
        let typed = ShortName.text(model.text.trimmingCharacters(in: .whitespaces))
        nothing.text = String(localized: "No folder for “\(typed)”")
        return nothing
    }

    private func show(_ views: [NSView]) {
        guard views != arrangedSubviews else { return }
        setViews(views, in: .top)
        isHidden = views.isEmpty
        // Setting the views drops the constraints of those that were there already.
        NSLayoutConstraint.deactivate(widths)
        widths = views.map {
            $0.widthAnchor.constraint(equalTo: widthAnchor, constant: -2 * Self.inset)
        }
        NSLayoutConstraint.activate(widths)
    }
}
