import AppKit
import TreewiseCore
import TreewiseFileSystem
import TreewiseUI

/// The sheet where the user points at a folder to learn from, which is the leave to read it
/// (ADR 0186, ADR 0187): the folders below it to tick, names to leave out, and the years.
@MainActor
enum SmartFilingSourceSheet {
    /// How long opening waits for the folders, so the sheet mostly opens with them in it.
    private static let grace: Duration = .milliseconds(400)
    /// Whether a sheet is about to open, so a second click opens no second one.
    private static var isOpening = false

    static func present(
        _ model: SmartFilingSourceModel, keeper: SmartFilingKeeper, on window: NSWindow
    ) {
        guard !isOpening else { return }
        isOpening = true
        let looking = Task { await model.look(from: keeper) }
        Task {
            _ = await looking.value(within: grace)
            isOpening = false
            guard window.isVisible else { return looking.cancel() }
            open(model, looking, keeper: keeper, on: window)
        }
    }

    private static func open(
        _ model: SmartFilingSourceModel, _ looking: Task<Bool, Never>, keeper: SmartFilingKeeper,
        on window: NSWindow
    ) {
        let sheet = SmartFilingSourceController(
            model: model, isFull: model.isNew && keeper.keptInAll >= keeper.limit)
        let sheetWindow = GrowingSheetWindow(
            sheet, keptAs: "smartFilingFoldersSize", on: window)
        let updating = Task {
            // What Treewise knew may have changed since.
            if await looking.value, !Task.isCancelled { await model.lookAgain(from: keeper) }
        }
        sheet.finish = { [weak window, weak sheetWindow] learns in
            guard let window, let sheetWindow else { return }
            looking.cancel()
            updating.cancel()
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
    private static let width = SheetLayout.listWidth
    /// Nine rows whole, between the list's borders.
    private static let listHeight: CGFloat = 9 * 24 + 2
    /// What a checkbox takes beside its title, more than a label does.
    private static let titleSlack: CGFloat = 10
    private static var innerWidth: CGFloat { width - 2 * SheetLayout.margin }

    private let model: SmartFilingSourceModel
    /// Whether Smart Filing keeps as much as it may already, so a new folder is not read
    /// (ADR 0192).
    private let isFull: Bool
    /// Called with whether to learn from the folder.
    var finish: (Bool) -> Void = { _ in }

    private let table = NSTableView()
    private var lines: [SmartFilingSelection.Line] = []
    /// The width the folders' names were last shortened to.
    private var shownWidth: CGFloat = 0
    private lazy var folderNames = SmartFilingFolderNames(of: [], below: model.folder.rawValue)
    /// Every folder but those that go with one left out above them.
    private var choosable: [SmartFilingSelection.Line] { lines.filter { !$0.isLeftOutAbove } }
    private lazy var all = CheckAllBox { [weak self] in self?.setAll($0) }
    private let names = NSTextField()
    // A text of one line from the start, so the sheet keeps its height.
    private let yearsNote = SettingsList.note(" ", width: SmartFilingSourceController.innerWidth)
    private let looking = LookingForFolders()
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
        let folder = ShortName.text(
            (model.folder.rawValue as NSString).lastPathComponent, most: ShortName.mostInTitle)
        let title = SheetLayout.title(String(localized: "Learn from “\(folder)”"))
        title.toolTip = (model.folder.rawValue as NSString).lastPathComponent
        let leave = SettingsList.note(
            String(
                localized:
                    "Choose the folders Treewise may read."
            ), width: Self.innerWidth)
        let more = LinkButton(String(localized: "More About This…")) {
            SmartFilingService.showMoreAbout()
        }
        let buttons = SheetLayout.buttonRow(
            cancel: ClosureButton(title: String(localized: "Cancel")) { [weak self] in
                self?.finish(false)
            }, confirm: read)
        read.setAccessibilityIdentifier("smartFilingRead")
        let (list, choices) = (list(), choices())
        view = SheetLayout.growing(
            [title, leave, more, all, list, choices, yearsNote, buttons],
            full: [list, choices, buttons])
        Observing.follow(self) { $0.update() }
    }

    private func list() -> NSView {
        table.addTableColumn(NSTableColumn(identifier: .init("folder")))
        table.selectionHighlightStyle = .none
        table.dataSource = self
        table.delegate = self
        table.setAccessibilityLabel(String(localized: "Folders to read"))
        table.setAccessibilityIdentifier("smartFilingFolders")
        return looking.over(SettingsList.growingScroll(table, height: Self.listHeight))
    }

    override func viewDidLayout() {
        super.viewDidLayout()
        // The names are shortened to the width the list has.
        guard table.bounds.width != shownWidth else { return }
        shownWidth = table.bounds.width
        table.reloadData()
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
        names.trailingAnchor.constraint(equalTo: form.grid.trailingAnchor).isActive = true
        return form.grid
    }

    /// Reads every folder, or none, from the top down: one left out takes those in it along.
    private func setAll(_ isOn: Bool) {
        for line in lines where line.isRead != isOn { model.setReads(line.folder, isOn) }
    }

    private func update() {
        let selection = model.selection
        looking.shows = model.isLooking
        // Their room is kept, so nothing moves once the folders are there.
        all.showsInItsRoom(selection?.lines.isEmpty == false)
        read.showsInItsRoom(!model.isLooking || !model.isNew)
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
        folderNames = SmartFilingFolderNames(
            of: found.map(\.folder), below: model.folder.rawValue)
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
        let name = folderNames.name(of: line.folder)
        let box = ClosureCheckbox(title: "") { [model] in model.setReads(line.folder, $0) }
        box.state = line.isRead ? .on : .off
        box.isEnabled = !line.isLeftOutAbove
        box.toolTip = name.way
        let count = NSTextField(
            labelWithString: String(localized: "\(line.documents) documents"))
        count.textColor = .secondaryLabelColor
        var trailing: [NSView] = [count]
        if model.source.copies.contains(line.folder) {
            let tag = NSTextField(labelWithString: String(localized: "looks like copies"))
            tag.textColor = Tint.problem
            tag.font = TextStyle.small
            trailing.insert(tag, at: 0)
        }
        let row = NSStackView()
        let taken = trailing.reduce(box.fittingSize.width) {
            $0 + $1.fittingSize.width + row.spacing
        }
        let color: NSColor = box.isEnabled ? .labelColor : .disabledControlTextColor
        box.attributedTitle = FolderNameText.text(
            name, width: table.bounds.width - taken - Self.titleSlack, color: color)
        box.setAccessibilityLabel(name.above.map { "\(name.own), \($0)" } ?? name.own)
        row.setViews([box], in: .leading)
        row.setViews(trailing, in: .trailing)
        return row
    }
}
