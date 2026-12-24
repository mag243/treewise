import AppKit
import TreewiseModuleInterface
import TreewiseUI

/// What Treewise learned from a folder (ADR 0186): how well it names the folder of the
/// documents it read, what asks for a look, and how each folder did.
@MainActor
enum SmartFilingReportSheet {
    /// Shows the report of the folder `id`; `change` opens the sheet with its folders.
    static func present(
        of id: String, keeper: SmartFilingKeeper, on window: NSWindow,
        change: @escaping @MainActor () -> Void
    ) {
        guard let learned = keeper.learned.first(where: { $0.id == id }) else { return }
        let sheet = SmartFilingReportController(learned: learned)
        let sheetWindow = NSWindow(contentViewController: sheet)
        sheet.finish = { [weak window, weak sheetWindow] ending in
            guard let window, let sheetWindow else { return }
            window.endSheet(sheetWindow)
            switch ending {
            case .done: break
            case .change: change()
            case .include(let copies):
                var source = learned.folder.source
                source.setReads(copies, true)
                let folder = learned.folder.path
                Task { await keeper.learn(from: .init(folder), source) }
            }
        }
        window.beginSheet(sheetWindow)
    }
}

@MainActor
private final class SmartFilingReportController: NSViewController, NSTableViewDataSource,
    NSTableViewDelegate
{
    /// How the sheet ends.
    enum Ending {
        case done
        case change
        /// A folder of copies is read all the same.
        case include([String])
    }

    private static let width = SheetLayout.width
    /// The most folders the list shows at once, whole; with fewer it is as high as its rows.
    private static let mostRows = 9
    /// The list's border, above and below its rows.
    private static let border: CGFloat = 1
    private static let cellPadding: CGFloat = 2
    private static let remarkSpacing: CGFloat = 8
    private static let symbolSize: CGFloat = 16
    private static let scorePadding: CGFloat = 16
    private static let confusedWidth: CGFloat = 156
    private static var innerWidth: CGFloat { width - 2 * SheetLayout.margin }

    /// The list's columns.
    private enum Column: String, CaseIterable {
        case folder, score, confused

        var title: String {
            switch self {
            case .folder: String(localized: "Folder")
            case .score: String(localized: "Correct")
            case .confused: String(localized: "Confused with")
            }
        }
    }

    private let learned: SmartFilingKeeper.Learned
    var finish: (Ending) -> Void = { _ in }
    private let table = NSTableView()
    /// The folders, those that ask for a look first.
    private let folders: [SmartFilingReport.Folder]
    private let names: SmartFilingFolderNames
    /// The width the folders' names were last shortened to.
    private var shownWidth: CGFloat = 0
    private lazy var scroll = SettingsList.scroll(
        table, width: Self.innerWidth, height: listHeight, hasHeader: true)

    init(learned: SmartFilingKeeper.Learned) {
        self.learned = learned
        folders = learned.knowledge?.report.map(SmartFilingReportText.worstFirst) ?? []
        names = SmartFilingFolderNames(
            of: folders.map(\.folders), below: learned.folder.path)
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    private var listHeight: CGFloat {
        let row = table.rowHeight + table.intercellSpacing.height
        let header = table.headerView?.frame.height ?? 0
        return header + CGFloat(min(folders.count, Self.mostRows)) * row + 2 * Self.border
    }

    override func loadView() {
        let folder = ShortName.text(
            (learned.folder.path as NSString).lastPathComponent, most: ShortName.mostInTitle)
        let title = SheetLayout.title(
            String(localized: "What Treewise Learned from “\(folder)”"))
        title.toolTip = (learned.folder.path as NSString).lastPathComponent
        let summary = NSTextField(
            wrappingLabelWithString: SmartFilingReportText.summary(of: learned))
        summary.preferredMaxLayoutWidth = Self.innerWidth
        setUpList()
        let change = ClosureButton(title: String(localized: "Edit Folders…")) { [weak self] in
            self?.finish(.change)
        }
        let done = ClosureButton(title: String(localized: "Done")) { [weak self] in
            self?.finish(.done)
        }
        let buttons = SheetLayout.buttonRow(leading: [change], cancel: nil, confirm: done)
        buttons.widthAnchor.constraint(equalToConstant: Self.innerWidth).isActive = true
        let stack = SheetLayout.column(
            [title, summary] + SmartFilingReportText.remarks(of: learned).map(row(for:))
                + [scroll, buttons])
        stack.widthAnchor.constraint(equalToConstant: Self.width).isActive = true
        view = stack
        scroll.isHidden = folders.isEmpty
    }

    /// Escape closes the report, which has nothing to cancel.
    override func cancelOperation(_ sender: Any?) { finish(.done) }

    private func row(for remark: SmartFilingReportText.Remark) -> NSView {
        let symbol = NSImageView(
            image: NSImage(
                systemSymbolName: remark.copies == nil ? "info.circle" : "doc.on.doc",
                accessibilityDescription: nil) ?? NSImage())
        symbol.contentTintColor = .secondaryLabelColor
        symbol.widthAnchor.constraint(equalToConstant: Self.symbolSize).isActive = true
        let include = remark.copies.map { copies in
            LinkButton(String(localized: "Include")) { [weak self] in
                self?.finish(.include(copies))
            }
        }
        let used =
            Self.symbolSize + Self.remarkSpacing
            + (include.map { $0.fittingSize.width + Self.remarkSpacing } ?? 0)
        let text = NSTextField(wrappingLabelWithString: remark.text)
        text.toolTip = remark.fullNames
        text.preferredMaxLayoutWidth = Self.innerWidth - used
        let row = NSStackView(views: [symbol, text] + [include].compactMap { $0 })
        row.alignment = .firstBaseline
        row.spacing = Self.remarkSpacing
        return row
    }

    /// The score takes the width its words need, in any language, and the folder the rest.
    /// What a folder is confused with has a column only where there is such a folder.
    private func setUpList() {
        let hasMixups = learned.knowledge?.report?.mixups.isEmpty == false
        for column in Column.allCases where column != .confused || hasMixups {
            let made = NSTableColumn(identifier: .init(column.rawValue))
            made.title = column.title
            table.addTableColumn(made)
            guard column != .folder else { continue }
            made.resizingMask = []
            if column == .score { made.headerCell.alignment = .right }
            made.width =
                column == .confused
                ? Self.confusedWidth : made.headerCell.cellSize.width + Self.scorePadding
        }
        table.columnAutoresizingStyle = .firstColumnOnlyAutoresizingStyle
        table.allowsColumnReordering = false
        table.allowsColumnResizing = false
        table.selectionHighlightStyle = .none
        table.dataSource = self
        table.delegate = self
        table.setAccessibilityLabel(String(localized: "Folders"))
        table.setAccessibilityIdentifier("smartFilingReportFolders")
    }

    override func viewDidLayout() {
        super.viewDidLayout()
        table.sizeToFit()
        // The names are shortened to the width the column has only now.
        let width = table.tableColumns.first?.width ?? 0
        guard width != shownWidth else { return }
        shownWidth = width
        table.reloadData()
    }

    func numberOfRows(in tableView: NSTableView) -> Int { folders.count }

    func tableView(_ tableView: NSTableView, shouldSelectRow row: Int) -> Bool { false }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int)
        -> NSView?
    {
        guard let column = tableColumn.flatMap({ Column(rawValue: $0.identifier.rawValue) })
        else { return nil }
        let folder = folders[row]
        let name = names.name(of: folder.folders)
        let label = NSTextField(labelWithString: "")
        label.lineBreakMode = .byTruncatingMiddle
        label.toolTip =
            SmartFilingReportText.meaning(ofScoreOf: folder, below: learned.folder.path)
            ?? name.way
        switch column {
        case .folder:
            label.attributedStringValue = FolderNameText.text(
                name, width: tableColumn?.width ?? 0)
            label.toolTip = name.way
        case .score:
            label.stringValue = SmartFilingReportText.score(folder) ?? "–"
            label.alignment = .right
            label.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
        case .confused:
            let confused = learned.knowledge?.report.flatMap {
                SmartFilingReportText.confusedWith(folder, in: $0, names: names)
            }
            label.stringValue = confused?.text ?? ""
            label.toolTip = confused?.way
        }
        return centred(label)
    }

    /// A cell with `label` in the middle of its height, which a label alone fills from the top.
    private func centred(_ label: NSTextField) -> NSView {
        let cell = NSTableCellView()
        label.translatesAutoresizingMaskIntoConstraints = false
        cell.addSubview(label)
        cell.textField = label
        NSLayoutConstraint.activate([
            label.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
            label.leadingAnchor.constraint(
                equalTo: cell.leadingAnchor, constant: Self.cellPadding),
            label.trailingAnchor.constraint(
                equalTo: cell.trailingAnchor, constant: -Self.cellPadding),
        ])
        return cell
    }
}
