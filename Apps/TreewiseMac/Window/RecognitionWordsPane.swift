import AppKit
import TreewiseCore
import TreewiseUI

/// The right side of the Recognition list's editor (ADR 0159): the chosen part's title and
/// what its words are for, the user's words in a table with + and −, or the sender names in
/// two columns with a search field, and the add-on's own words below, folded per language
/// with a switch each, under a line that says which languages documents are read in
/// (ADR 0162). The table takes the height the rest leaves, and where the rest leaves too
/// little the pane scrolls, so the window's buttons below it stay where they are.
@MainActor
final class RecognitionWordsPane: NSObject, NSTableViewDataSource, NSTableViewDelegate,
    NSTextFieldDelegate, NSSearchFieldDelegate
{
    private static let margin: CGFloat = 14
    private static let spacing: CGFloat = 8
    private static let width: CGFloat = 420
    /// The least height of the table: its header and a few rows.
    private static let leastTableHeight: CGFloat = 96
    private static let wordColumn = NSUserInterfaceItemIdentifier("word")
    private static let documentColumn = NSUserInterfaceItemIdentifier("document")
    private static let namesColumn = NSUserInterfaceItemIdentifier("names")

    private let model: RecognitionListModel
    private let title = SettingsList.heading("")
    private let explanation = SettingsList.note("", width: width)
    private let search = NSSearchField()
    private let table = NSTableView()
    private let readLine = SettingsList.note("", width: width)
    private lazy var languages = RecognitionLanguageGroups(model: model)
    private lazy var remove = ActionButton(
        title: String(localized: "Remove"), symbol: "minus"
    ) { [weak self] in self?.removeSelected() }
    /// A new row being typed, not yet in the list: a word, or a sender's two forms.
    private var pending: [String]?
    private(set) lazy var view: NSView = makeView()

    init(model: RecognitionListModel) {
        self.model = model
        super.init()
    }

    /// A section's name in the source list and as the pane's title.
    static func title(of section: RecognitionListModel.Section) -> String {
        switch section {
        case .field(.number): String(localized: "Number")
        case .field(.subject): String(localized: "Subject")
        case .field(.date): String(localized: "Date")
        case .kind(.invoice): String(localized: "Invoice")
        case .kind(.quote): String(localized: "Quote")
        case .kind(.tax): String(localized: "Tax document")
        case .kind(.letter): String(localized: "Letter")
        case .kind(.contract): String(localized: "Contract")
        case .senders: String(localized: "Sender names")
        }
    }

    private static func explanation(of section: RecognitionListModel.Section) -> String {
        switch section {
        case .field(.number):
            String(
                localized: "The words before the number {number} takes, as “Factuurnummer: F26009”."
            )
        case .field(.subject):
            String(
                localized: "The words before the subject {subject} takes, as “Betreft: new gutter”."
            )
        case .field(.date):
            String(
                localized:
                    "The words before the document’s own date, as “Factuurdatum: 12-03-2026”.")
        case .kind:
            String(
                localized: "Words that make a document this kind for {kind}, as a heading says it.")
        case .senders:
            String(
                localized: "A sender as the document writes it, and the name your files give it.")
        }
    }

    private func makeView() -> NSView {
        search.placeholderString = String(localized: "Search")
        search.delegate = self
        table.dataSource = self
        table.delegate = self
        // The columns share the table's width, so no empty column shows at its end.
        table.columnAutoresizingStyle = .uniformColumnAutoresizingStyle
        table.setAccessibilityLabel(String(localized: "Your words"))
        let scroll = NSScrollView()
        scroll.documentView = table
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.borderType = .bezelBorder
        scroll.widthAnchor.constraint(equalToConstant: Self.width).isActive = true
        scroll.heightAnchor.constraint(greaterThanOrEqualToConstant: Self.leastTableHeight)
            .isActive = true
        scroll.setContentHuggingPriority(.init(1), for: .vertical)
        let add = ActionButton(title: String(localized: "Add"), symbol: "plus") { [weak self] in
            self?.addRow()
        }
        let buttons = NSStackView(views: [add, remove])
        let stack = NSStackView(views: [
            readLine, title, explanation, search, scroll, buttons, languages.view,
        ])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = Self.spacing
        stack.edgeInsets = NSEdgeInsets(
            top: Self.margin, left: Self.margin, bottom: Self.margin, right: Self.margin)
        Observing.follow(self) { $0.update() }
        return scrolling(stack)
    }

    /// `stack` in a scroll view: as high as what shows of it while its parts fit, the table
    /// taking what is left, and higher, scrolling, once they do not.
    private func scrolling(_ stack: NSStackView) -> NSView {
        let document = FlippedView()
        document.addSubview(stack)
        let pane = NSScrollView()
        pane.documentView = document
        pane.hasVerticalScroller = true
        pane.autohidesScrollers = true
        pane.drawsBackground = false
        stack.translatesAutoresizingMaskIntoConstraints = false
        document.translatesAutoresizingMaskIntoConstraints = false
        let shown = pane.contentView
        // Weaker than what keeps a text or a button whole, so the parts decide the height
        // once they need more than shows.
        let fits = document.heightAnchor.constraint(equalTo: shown.heightAnchor)
        fits.priority = .defaultLow
        NSLayoutConstraint.activate([
            document.topAnchor.constraint(equalTo: shown.topAnchor),
            document.leadingAnchor.constraint(equalTo: shown.leadingAnchor),
            document.widthAnchor.constraint(equalTo: shown.widthAnchor),
            document.heightAnchor.constraint(greaterThanOrEqualTo: shown.heightAnchor),
            fits,
            stack.leadingAnchor.constraint(equalTo: document.leadingAnchor),
            stack.topAnchor.constraint(equalTo: document.topAnchor),
            stack.bottomAnchor.constraint(equalTo: document.bottomAnchor),
            pane.widthAnchor.constraint(
                greaterThanOrEqualToConstant: Self.width + 2 * Self.margin),
        ])
        return pane
    }

    private func update() {
        let section = model.selected
        let isSenders = section == .senders
        _ = isSenders ? model.senders(matching: search.stringValue).count : model.words.count
        title.stringValue = Self.title(of: section)
        explanation.stringValue = Self.explanation(of: section)
        search.isHidden = !isSenders
        setColumns(forSenders: isSenders)
        readLine.stringValue = RecognitionLanguageGroups.readLine(model.readLanguages)
        readLine.isHidden = model.languages.isEmpty
        languages.update()
        pending = nil
        table.reloadData()
        remove.isEnabled = false
    }

    private func setColumns(forSenders: Bool) {
        let wanted = forSenders ? [Self.documentColumn, Self.namesColumn] : [Self.wordColumn]
        guard table.tableColumns.map(\.identifier) != wanted else { return }
        for column in table.tableColumns { table.removeTableColumn(column) }
        let titles: [NSUserInterfaceItemIdentifier: String] = [
            Self.wordColumn: String(localized: "Your words"),
            Self.documentColumn: String(localized: "In the document"),
            Self.namesColumn: String(localized: "In names"),
        ]
        for identifier in wanted {
            let column = NSTableColumn(identifier: identifier)
            column.title = titles[identifier] ?? ""
            table.addTableColumn(column)
        }
        table.sizeToFit()
    }

    // MARK: - Adding and removing

    private var shownSenders: [RecognitionList.Sender] {
        model.senders(matching: search.stringValue)
    }

    private var rowCount: Int {
        (model.selected == .senders ? shownSenders.count : model.words.count)
    }

    private func addRow() {
        pending = model.selected == .senders ? ["", ""] : [""]
        table.reloadData()
        let row = rowCount
        table.selectRowIndexes([row], byExtendingSelection: false)
        table.editColumn(0, row: row, with: nil, select: true)
    }

    private func removeSelected() {
        let row = table.selectedRow
        guard row >= 0, row < rowCount else { return }
        if model.selected == .senders {
            model.removeSender(inDocument: shownSenders[row].inDocument)
        } else {
            model.remove(model.words[row])
        }
    }

    // MARK: - NSTableViewDataSource and NSTableViewDelegate

    func numberOfRows(in tableView: NSTableView) -> Int {
        rowCount + (pending == nil ? 0 : 1)
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int)
        -> NSView?
    {
        guard let identifier = tableColumn?.identifier else { return nil }
        let field = NSTextField(string: text(at: row, column: identifier))
        field.isBordered = false
        field.drawsBackground = false
        field.delegate = self
        field.identifier = identifier
        field.isEditable = row == rowCount
        field.tag = row
        return SettingsList.cell(field)
    }

    private func text(at row: Int, column: NSUserInterfaceItemIdentifier) -> String {
        guard row < rowCount else {
            return column == Self.namesColumn ? pending?.last ?? "" : pending?.first ?? ""
        }
        guard model.selected == .senders else { return model.words[row] }
        let sender = shownSenders[row]
        return column == Self.namesColumn ? sender.inNames : sender.inDocument
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        remove.isEnabled = table.selectedRow >= 0 && table.selectedRow < rowCount
    }

    // MARK: - NSTextFieldDelegate and NSSearchFieldDelegate

    func controlTextDidChange(_ notification: Notification) {
        if notification.object as? NSSearchField === search { update() }
    }

    /// A new row is added once its word, or both of a sender's forms, are typed.
    func controlTextDidEndEditing(_ notification: Notification) {
        guard let field = notification.object as? NSTextField, field !== search,
            var typed = pending
        else { return }
        let index = field.identifier == Self.namesColumn ? 1 : 0
        typed[index] = field.stringValue
        pending = typed
        if model.selected == .senders {
            guard typed.allSatisfy({ !$0.trimmingCharacters(in: .whitespaces).isEmpty }) else {
                if index == 0 { table.editColumn(1, row: rowCount, with: nil, select: true) }
                return
            }
            pending = nil
            model.addSender(inDocument: typed[0], inNames: typed[1])
        } else {
            pending = nil
            model.add(typed[0])
        }
        table.reloadData()
    }
}
