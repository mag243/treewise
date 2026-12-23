import AppKit
import TreewiseCore
import TreewiseUI

/// Insert Field beside a pattern's field (ADR 0200): a pull-down of the fields the pattern
/// can hold, each with what it is, put where the cursor was. Its fields are read each time
/// it opens; typing a brace completes the same ones (ADR 0156).
@MainActor
final class InsertFieldButton: NSPopUpButton, NSMenuDelegate {
    private static let separator = "   "

    private let keywords: @MainActor () -> [CompletionKeyword]
    private let insert: @MainActor (String) -> Void

    /// A pull-down of `keywords`; `insert` gets what the one chosen writes.
    init(
        keywords: @escaping @MainActor () -> [CompletionKeyword],
        insert: @escaping @MainActor (String) -> Void
    ) {
        self.keywords = keywords
        self.insert = insert
        super.init(frame: .zero, pullsDown: true)
        addItem(withTitle: String(localized: "Insert Field"))
        menu?.delegate = self
        setAccessibilityLabel(String(localized: "Insert Field"))
        setContentCompressionResistancePriority(.required, for: .horizontal)
        setContentHuggingPriority(.required, for: .horizontal)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        // The first item is the button's title.
        menu.addItem(
            NSMenuItem(
                title: String(localized: "Insert Field"), action: nil, keyEquivalent: ""))
        let insert = insert
        for keyword in CompletionKeywords.insertable(keywords()) {
            let item = ClosureMenuItem("{\(keyword.name)}") {
                insert(CompletionKeywords.inserted(keyword))
            }
            item.attributedTitle = Self.title(of: keyword)
            menu.addItem(item)
        }
    }

    private static func title(of keyword: CompletionKeyword) -> NSAttributedString {
        let title = NSMutableAttributedString(
            string: "{\(keyword.name)}", attributes: [.font: TextStyle.pattern])
        guard !keyword.what.isEmpty else { return title }
        title.append(
            NSAttributedString(
                string: separator + keyword.what,
                attributes: [
                    .font: TextStyle.small, .foregroundColor: NSColor.secondaryLabelColor,
                ]))
        return title
    }
}
