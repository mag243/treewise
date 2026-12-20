import AppKit
import TreewiseModuleInterface
import TreewiseUI

/// What Treewise learned from a folder (ADR 0186): how well it names the folder of the
/// documents it read, what asks for a look, and all the folders behind a button.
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

    private static let width: CGFloat = 560
    private static let listHeight: CGFloat = 200
    private static let remarkSpacing: CGFloat = 8
    private static let symbolSize: CGFloat = 16
    private static var innerWidth: CGFloat { width - 2 * SheetLayout.margin }

    private let learned: SmartFilingKeeper.Learned
    var finish: (Ending) -> Void = { _ in }
    private let table = NSTableView()
    private let scroll = NSScrollView()
    private lazy var all = ClosureButton(title: "") { [weak self] in self?.toggleAll() }

    init(learned: SmartFilingKeeper.Learned) {
        self.learned = learned
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    private var folders: [SmartFilingReport.Folder] { learned.knowledge?.report?.folders ?? [] }

    override func loadView() {
        let folder = (learned.folder.path as NSString).lastPathComponent
        let title = NSTextField(
            labelWithString: String(localized: "What Treewise learned from “\(folder)”"))
        title.font = .preferredFont(forTextStyle: .headline)
        title.lineBreakMode = .byTruncatingMiddle
        title.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let summary = NSTextField(
            wrappingLabelWithString: SmartFilingReportText.summary(of: learned))
        summary.preferredMaxLayoutWidth = Self.innerWidth
        setUpList()
        let change = ClosureButton(title: String(localized: "Change Folders…")) { [weak self] in
            self?.finish(.change)
        }
        let done = ClosureButton(title: String(localized: "Done")) { [weak self] in
            self?.finish(.done)
        }
        let buttons = SheetLayout.buttonRow(leading: [all, change], cancel: nil, confirm: done)
        buttons.widthAnchor.constraint(equalToConstant: Self.innerWidth).isActive = true
        let stack = SheetLayout.column(
            [title, summary] + SmartFilingReportText.remarks(of: learned).map(row(for:))
                + [scroll, buttons])
        stack.widthAnchor.constraint(equalToConstant: Self.width).isActive = true
        view = stack
        showAll(false)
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
            LinkButton(String(localized: "Include…")) { [weak self] in
                self?.finish(.include(copies))
            }
        }
        let used =
            Self.symbolSize + Self.remarkSpacing
            + (include.map { $0.fittingSize.width + Self.remarkSpacing } ?? 0)
        let text = NSTextField(wrappingLabelWithString: remark.text)
        text.preferredMaxLayoutWidth = Self.innerWidth - used
        let row = NSStackView(views: [symbol, text] + [include].compactMap { $0 })
        row.alignment = .firstBaseline
        row.spacing = Self.remarkSpacing
        return row
    }

    private func setUpList() {
        for (id, width) in [("folder", 0.5), ("sureness", 0.28), ("score", 0.22)] {
            let column = NSTableColumn(identifier: .init(id))
            column.width = Self.innerWidth * width
            table.addTableColumn(column)
        }
        table.headerView = nil
        table.style = .fullWidth
        table.selectionHighlightStyle = .none
        table.dataSource = self
        table.delegate = self
        table.setAccessibilityLabel(String(localized: "All folders"))
        scroll.documentView = table
        scroll.hasVerticalScroller = true
        scroll.borderType = .bezelBorder
        NSLayoutConstraint.activate([
            scroll.widthAnchor.constraint(equalToConstant: Self.innerWidth),
            scroll.heightAnchor.constraint(equalToConstant: Self.listHeight),
        ])
    }

    private func toggleAll() { showAll(scroll.isHidden) }

    private func showAll(_ shows: Bool) {
        scroll.isHidden = !shows
        all.title = shows ? String(localized: "Hide Folders") : String(localized: "All Folders…")
        all.isHidden = folders.isEmpty
        preferredContentSize = view.fittingSize
    }

    func numberOfRows(in tableView: NSTableView) -> Int { folders.count }

    func tableView(_ tableView: NSTableView, shouldSelectRow row: Int) -> Bool { false }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int)
        -> NSView?
    {
        let folder = folders[row]
        let text =
            switch tableColumn?.identifier.rawValue {
            case "folder": SmartFilingReportText.name(folder.folders, below: learned.folder.path)
            case "sureness": SmartFilingReportText.sureness(folder)
            default: SmartFilingReportText.score(folder) ?? ""
            }
        let label = NSTextField(labelWithString: text)
        label.lineBreakMode = .byTruncatingMiddle
        label.toolTip = text
        if tableColumn?.identifier.rawValue != "folder" { label.textColor = .secondaryLabelColor }
        return label
    }
}
