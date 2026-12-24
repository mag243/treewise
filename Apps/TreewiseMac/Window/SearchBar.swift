import AppKit
import TreewiseCore
import TreewiseUI

/// The bar above a folder's list while the user searches (ADR 0202): whether to look in
/// the subfolders too, the filters for kind, date and size, and how far the search is.
@MainActor
final class SearchBar: NSStackView {
    private static let padding: CGFloat = 6
    private static let sidePadding: CGFloat = 10
    private static let rowSpacing: CGFloat = 5
    /// The width below which the filters go on a row of their own.
    private static let oneRowWidth: CGFloat = 600

    /// A filter that is on stands out by weight too, not by colour alone.
    private static let chosenFont = NSFont.systemFont(
        ofSize: NSFont.smallSystemFontSize, weight: .semibold)
    /// The height of the row with Clear and Stop, also while neither shows, so the list
    /// does not move when they come.
    private static let rowHeight: CGFloat = 20

    private let browser: BrowserState
    private var tab: TabModel.ID?
    private lazy var subfolders = SettingsForm.checkbox("Subfolders") { [weak self] includes in
        guard let self, let tab else { return }
        browser.setSearchesSubfolders(includes, in: tab)
    }
    private lazy var kind = filter(SearchKind.allCases, "Kind", SearchText.title(of:)) {
        $0.kind = $1
    }
    private lazy var date = filter(SearchDate.allCases, "Date Modified", SearchText.title(of:)) {
        $0.date = $1
    }
    private lazy var size = filter(SearchSize.allCases, "Size", SearchText.title(of:)) {
        $0.size = $1
    }
    private lazy var clear = SettingsForm.button("Clear") { [weak self] in
        guard let self, let tab else { return }
        browser.clearSearch(in: tab)
    }
    private lazy var stop = SettingsForm.button("Stop") { [weak self] in
        guard let self, let tab else { return }
        browser.stopSearch(in: tab)
    }
    private let count = NSTextField(labelWithString: "")
    private let first = NSStackView()
    private let second = NSStackView()

    init(browser: BrowserState) {
        self.browser = browser
        super.init(frame: .zero)
        orientation = .vertical
        alignment = .leading
        spacing = Self.rowSpacing
        edgeInsets = NSEdgeInsets(
            top: Self.padding, left: Self.sidePadding, bottom: Self.padding,
            right: Self.sidePadding)
        count.font = TextStyle.small
        count.textColor = .secondaryLabelColor
        count.lineBreakMode = .byTruncatingTail
        count.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        for control in [subfolders, kind, date, size, clear, stop] as [NSControl] {
            control.controlSize = .small
            control.font = TextStyle.small
        }
        for (view, name) in [
            (subfolders, "searchSubfolders"), (kind, "searchKind"), (date, "searchDate"),
            (size, "searchSize"), (clear, "searchClear"), (stop, "searchStop"),
            (count, "searchCount"),
        ] as [(NSView, String)] {
            view.setAccessibilityIdentifier(name)
        }
        for row in [first, second] {
            addArrangedSubview(row)
            row.widthAnchor.constraint(
                equalTo: widthAnchor, constant: -2 * Self.sidePadding
            ).isActive = true
        }
        first.heightAnchor.constraint(greaterThanOrEqualToConstant: Self.rowHeight).isActive = true
        arrange(inTwoRows: true)
        setAccessibilityIdentifier("searchBar")
        isHidden = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    /// Shows what `tab` searches for and how far it is.
    func show(_ tab: TabModel.ID, results: Int) {
        self.tab = tab
        let content = browser.content(of: tab)
        let search = content.search
        subfolders.state = browser.searchesSubfolders(in: tab) ? .on : .off
        select(search.kind, among: SearchKind.allCases, in: kind)
        select(search.date, among: SearchDate.allCases, in: date)
        select(search.size, among: SearchSize.allCases, in: size)
        clear.isHidden = !search.isActive
        stop.isHidden = !content.isSearching
        let text = search.isActive ? SearchText.count(results, of: content) : ""
        if count.stringValue != text { count.stringValue = text }
    }

    /// In a narrow window or half, the filters go below the rest.
    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        let isNarrow = newSize.width < Self.oneRowWidth
        if isNarrow == second.isHidden { arrange(inTwoRows: isNarrow) }
    }

    private func arrange(inTwoRows twoRows: Bool) {
        let filters = [kind, date, size]
        first.setViews([subfolders] + (twoRows ? [] : filters) + [clear], in: .leading)
        first.setViews([count, stop], in: .trailing)
        second.setViews(twoRows ? filters : [], in: .leading)
        second.isHidden = !twoRows
    }

    /// A menu of `values` with any of them first, which puts the one chosen in the search.
    private func filter<Value: Sendable>(
        _ values: [Value], _ label: String.LocalizationValue, _ title: (Value?) -> String,
        change: @escaping @MainActor (inout SearchCriteria, Value?) -> Void
    ) -> NSPopUpButton {
        let titles = [title(nil)] + values.map { title($0) }
        let popUp = SettingsForm.popUp(titles, accessibilityLabel: label) { [weak self] index in
            guard let self, let tab else { return }
            var search = browser.content(of: tab).search
            change(&search, index > 0 ? values[index - 1] : nil)
            browser.setSearch(search, in: tab)
        }
        // Shorter in a narrow window, before anything runs out of it.
        popUp.setContentCompressionResistancePriority(
            .defaultLow + 1, for: .horizontal)
        return popUp
    }

    /// Shows the value chosen, in the accent colour when it filters.
    private func select<Value: Equatable>(
        _ value: Value?, among values: [Value], in popUp: NSPopUpButton
    ) {
        popUp.selectItem(at: value.flatMap(values.firstIndex(of:)).map { $0 + 1 } ?? 0)
        for item in popUp.itemArray { item.attributedTitle = nil }
        guard value != nil, let chosen = popUp.selectedItem else { return }
        chosen.attributedTitle = NSAttributedString(
            string: chosen.title,
            attributes: [.foregroundColor: NSColor.controlAccentColor, .font: Self.chosenFont])
    }
}
