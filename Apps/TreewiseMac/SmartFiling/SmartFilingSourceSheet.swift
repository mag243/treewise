import AppKit
import TreewiseCore
import TreewiseFileSystem
import TreewiseUI

/// The sheet where the user points at a folder to learn from, which is the leave to read it
/// (ADR 0186, ADR 0187): the folders below it to tick, names to leave out, and the years.
@MainActor
enum SmartFilingSourceSheet {
    static func present(
        _ model: SmartFilingSourceModel, keeper: SmartFilingKeeper, on window: NSWindow
    ) {
        let sheet = SmartFilingSourceController(
            model: model, isFull: model.isNew && keeper.keptInAll >= keeper.limit)
        let sheetWindow = NSWindow(contentViewController: sheet)
        let loading = Task { await model.load(from: keeper) }
        sheet.finish = { [weak window, weak sheetWindow] learns in
            guard let window, let sheetWindow else { return }
            loading.cancel()
            window.endSheet(sheetWindow)
            guard learns else { return }
            Task {
                await keeper.learn(from: model.folder, model.source, replacing: model.replacing)
            }
        }
        window.beginSheet(sheetWindow)
    }
}

@MainActor
private final class SmartFilingSourceController: NSViewController, NSTextFieldDelegate,
    NSTableViewDataSource, NSTableViewDelegate
{
    private static let width = SheetLayout.width
    private static let listHeight: CGFloat = 230
    private static var innerWidth: CGFloat { width - 2 * SheetLayout.margin }

    private let model: SmartFilingSourceModel
    /// Whether Smart Filing keeps as much as it may already, so a new folder is not read
    /// (ADR 0192).
    private let isFull: Bool
    /// Called with whether to learn from the folder.
    var finish: (Bool) -> Void = { _ in }

    private let table = NSTableView()
    private var lines: [SmartFilingSelection.Line] = []
    /// Every folder but those that go with one left out above them.
    private var choosable: [SmartFilingSelection.Line] { lines.filter { !$0.isLeftOutAbove } }
    private lazy var all = CheckAllBox { [weak self] in self?.setAll($0) }
    private let names = NSTextField()
    private let yearsNote = SettingsList.note("", width: SmartFilingSourceController.innerWidth)
    private let spinner = NSProgressIndicator()
    private lazy var years = SettingsForm.popUp(
        SmartFilingSourceModel.yearChoices.map(SmartFilingReportText.years),
        accessibilityLabel: "Years"
    ) { [model] in model.setYears(SmartFilingSourceModel.yearChoices[$0]) }
    private lazy var read = ClosureButton(title: "") { [weak self] in self?.finish(true) }

    init(model: SmartFilingSourceModel, isFull: Bool) {
        self.model = model
        self.isFull = isFull
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override func loadView() {
        let folder = (model.folder.rawValue as NSString).lastPathComponent
        let title = SheetLayout.title(String(localized: "Learn from “\(folder)”"))
        let leave = SettingsList.note(
            String(
                localized:
                    "Treewise reads the documents in the folders checked here to learn what belongs where. Of each document it keeps the words it uses, not its text, and only on the Mac that read it. Your other Macs with Smart Filing learn from this folder too."
            ), width: Self.innerWidth)
        let more = LinkButton(String(localized: "More About This…")) {
            SmartFilingService.showMoreAbout()
        }
        let hint = SettingsList.note(
            String(
                localized:
                    "A folder in every year or month is one line, with {year} for the year and {month} for the month."
            ),
            width: Self.innerWidth)
        let buttons = SheetLayout.buttonRow(
            leading: [spinner],
            cancel: ClosureButton(title: String(localized: "Cancel")) { [weak self] in
                self?.finish(false)
            }, confirm: read)
        buttons.widthAnchor.constraint(equalToConstant: Self.innerWidth).isActive = true
        read.setAccessibilityIdentifier("smartFilingRead")
        spinner.style = .spinning
        spinner.controlSize = .small
        spinner.isDisplayedWhenStopped = false
        spinner.startAnimation(nil)
        let stack = SheetLayout.column([
            title, leave, more, all, list(), hint, choices(), yearsNote, buttons,
        ])
        stack.widthAnchor.constraint(equalToConstant: Self.width).isActive = true
        view = stack
        Observing.follow(self) { $0.update() }
    }

    private func list() -> NSView {
        table.addTableColumn(NSTableColumn(identifier: .init("folder")))
        table.selectionHighlightStyle = .none
        table.dataSource = self
        table.delegate = self
        table.setAccessibilityLabel(String(localized: "Folders to read"))
        table.setAccessibilityIdentifier("smartFilingFolders")
        return SettingsList.scroll(table, width: Self.innerWidth, height: Self.listHeight)
    }

    private func choices() -> NSView {
        names.stringValue = model.leftOutNames
        names.placeholderString = String(localized: "Old*, Copies")
        names.delegate = self
        years.selectItem(
            at: SmartFilingSourceModel.yearChoices.firstIndex(of: model.source.years) ?? 0)
        let form = SettingsForm(labelWidth: nil)
        form.row("Also leave out folders named:", names)
        form.row("Years:", years)
        form.grid.widthAnchor.constraint(equalToConstant: Self.innerWidth).isActive = true
        names.trailingAnchor.constraint(equalTo: form.grid.trailingAnchor).isActive = true
        return form.grid
    }

    /// Reads every folder, or none, from the top down: one left out takes those in it along.
    private func setAll(_ isOn: Bool) {
        for line in lines where line.isRead != isOn { model.setReads(line.folder, isOn) }
    }

    private func update() {
        let selection = model.selection
        if selection != nil || model.isUnreadable { spinner.stopAnimation(nil) }
        read.title =
            model.isNew
            ? String(localized: "Read \(model.documents) Documents") : String(localized: "Save")
        // An existing folder can also be set to read less, down to nothing there.
        read.isEnabled = model.isNew ? model.canLearn : selection != nil
        if model.isUnreadable {
            yearsNote.stringValue = String(localized: "The folder cannot be read.")
            yearsNote.textColor = Tint.problem
        } else if isFull {
            yearsNote.stringValue = SmartFilingText.text(for: .tooMuch)
            yearsNote.textColor = Tint.problem
        } else if let selection {
            let online =
                model.onlyOnline > 0
                ? String(
                    localized:
                        "\(model.onlyOnline) documents are only in the cloud and are not read.")
                : nil
            let parts = [SmartFilingReportText.years(selection), online].compactMap { $0 }
            // A text of one line at least, so the sheet keeps its height.
            yearsNote.stringValue = parts.isEmpty ? " " : parts.joined(separator: " ")
        }
        let found = selection?.lines ?? []
        guard found != lines else { return }
        let isSameList = found.map(\.folder) == lines.map(\.folder)
        lines = found
        all.title = String(localized: "All \(choosable.count) folders")
        all.show(choosable.count(where: \.isRead), of: choosable.count)
        if isSameList {
            table.reloadData(forRowIndexes: IndexSet(found.indices), columnIndexes: [0])
        } else {
            table.reloadData()
        }
    }

    func controlTextDidChange(_ notification: Notification) {
        model.leftOutNames = names.stringValue
    }

    func numberOfRows(in tableView: NSTableView) -> Int { lines.count }

    func tableView(_ tableView: NSTableView, shouldSelectRow row: Int) -> Bool { false }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int)
        -> NSView?
    {
        let line = lines[row]
        let name = SmartFilingReportText.name(line.folder, below: model.folder.rawValue)
        let box = ClosureCheckbox(title: name) { [model] in model.setReads(line.folder, $0) }
        box.state = line.isRead ? .on : .off
        box.isEnabled = !line.isLeftOutAbove
        box.lineBreakMode = .byTruncatingMiddle
        box.toolTip = name
        box.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let count = NSTextField(
            labelWithString: String(localized: "\(line.documents) documents"))
        count.textColor = .secondaryLabelColor
        let row = NSStackView()
        row.setViews([box], in: .leading)
        var trailing: [NSView] = [count]
        if model.source.copies.contains(line.folder) {
            let tag = NSTextField(labelWithString: String(localized: "looks like copies"))
            tag.textColor = Tint.problem
            tag.font = TextStyle.small
            trailing.insert(tag, at: 0)
        }
        row.setViews(trailing, in: .trailing)
        return row
    }
}
