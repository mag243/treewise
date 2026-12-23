import AppKit
import TreewiseCore
import TreewiseUI

/// Settings › Commands (ADR 0155), in the style of Name Patterns (ADR 0068): the user's
/// commands, the default marked, put in order by dragging; + and − below them, Make
/// Default, and the chosen one's name, command and scope beneath. A command whose program
/// this Mac lacks is dimmed, one whose text came from outside this Mac has an orange dot at
/// the end of its row, and a terminal that runs no command says so.
@MainActor
final class CommandsSettingsTab: NSViewController, NSTableViewDataSource, NSTableViewDelegate {
    private static let listHeight: CGFloat = 150
    private static let spacing: CGFloat = 8
    private static let cellSpacing: CGFloat = 6
    private static let nameWidth: CGFloat = 170
    private static let dimmed: CGFloat = 0.45
    private static let dragType = NSPasteboard.PasteboardType("me.m-domain.treewise.command")

    private let settings: BrowserSettings
    private let table = NSTableView()
    private lazy var editor = CommandEditor(settings: settings)
    private let terminalNote = SettingsList.note("")
    private lazy var remove = ActionButton(
        title: String(localized: "Remove Command"), symbol: "minus"
    ) { [weak self] in self?.removeSelected() }
    private lazy var makeDefault = SettingsForm.button("Make Default") { [weak self] in
        guard let self, let selected else { return }
        settings.customCommands.makeDefault(selected.id)
    }
    private var shown: [CustomCommand] = []
    private var shownDefault: CustomCommand.ID?
    private var shownMissing: Set<String> = []
    private var shownStandings: [ApprovedCommands.Standing] = []
    private var selection: CustomCommand.ID?

    init(settings: BrowserSettings) {
        self.settings = settings
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    private var commands: CustomCommands { settings.customCommands }
    private var selected: CustomCommand? {
        commands.commands.first { $0.id == selection } ?? commands.commands.first
    }

    override func loadView() {
        let note = SettingsList.note(
            String(
                localized:
                    "Each runs in a new window of the terminal chosen in Other Apps, in the folder, as Open in Terminal does. ✓ marks the default, which ⌥⌃⌘T runs. They show under Commands in the context menu and the File menu."
            ))
        let stack = NSStackView(views: [
            SettingsList.heading(String(localized: "Commands")), note, list(), buttons(),
            editor.makeView(), terminalNote,
        ])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = Self.spacing
        view = SettingsList.pane(stack)
        Observing.follow(self) { $0.update() }
        SettingsList.fit(self)
    }

    /// A command being typed is kept when the user leaves the tab or the window.
    override func viewWillDisappear() {
        super.viewWillDisappear()
        editor.commit()
    }

    private func list() -> NSView {
        table.addTableColumn(NSTableColumn(identifier: .init("command")))
        table.dataSource = self
        table.delegate = self
        table.registerForDraggedTypes([Self.dragType])
        table.setAccessibilityLabel(String(localized: "Commands"))
        return SettingsList.scroll(table, height: Self.listHeight)
    }

    private func buttons() -> NSView {
        let addCommand: @MainActor () -> Void = { [weak self] in self?.addCommand() }
        let add = ActionButton(
            title: String(localized: "Add Command"), symbol: "plus", run: addCommand)
        remove.toolTip = String(localized: "Remove")
        let row = NSStackView()
        row.setViews([add, remove], in: .leading)
        row.setViews([makeDefault], in: .trailing)
        row.widthAnchor.constraint(equalToConstant: SettingsList.width).isActive = true
        return row
    }

    private func update() {
        let missing = AppServices.commandAvailability.missing
        let standings = commands.commands.map(settings.standing(of:))
        if commands.commands != shown || commands.defaultCommand?.id != shownDefault
            || missing != shownMissing || standings != shownStandings
        {
            shown = commands.commands
            shownDefault = commands.defaultCommand?.id
            shownMissing = missing
            shownStandings = standings
            table.reloadData()
        }
        let selected = selected
        if let row = shown.firstIndex(where: { $0.id == selected?.id }), table.selectedRow != row {
            table.selectRowIndexes([row], byExtendingSelection: false)
        }
        remove.isEnabled = selected != nil
        makeDefault.isEnabled = selected != nil && selected?.id != shownDefault
        editor.edit(
            selected,
            missingPrograms: selected.map(AppServices.commandAvailability.missingPrograms) ?? [],
            standing: selected.map(settings.standing(of:)) ?? .approved)
        let terminal = TerminalOpener.terminalWithoutCommands(in: settings)
        terminalNote.stringValue =
            terminal.map {
                String(
                    localized:
                        "\($0) can't run a command it is given. Choose Terminal or iTerm in Other Apps to use these."
                )
            } ?? ""
        terminalNote.isHidden = terminal == nil
    }

    private func addCommand() {
        if case .success(let id) = settings.customCommands.add(
            name: String(localized: "New Command"), command: "")
        {
            choose(id)
        }
    }

    private func removeSelected() {
        guard let selected else { return }
        settings.customCommands.remove(selected.id)
        choose(settings.customCommands.commands.first?.id)
    }

    private func choose(_ id: CustomCommand.ID?) {
        editor.commit()
        selection = id
        update()
    }

    // MARK: - NSTableViewDataSource and NSTableViewDelegate

    func numberOfRows(in tableView: NSTableView) -> Int {
        shown.count
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int)
        -> NSView?
    {
        let command = shown[row]
        let isDefault = command.id == shownDefault
        let check = NSImageView(
            image: NSImage(
                systemSymbolName: "checkmark",
                accessibilityDescription: String(localized: "Default")) ?? NSImage())
        check.contentTintColor = .controlAccentColor
        check.alphaValue = isDefault ? 1 : 0
        check.setAccessibilityElement(isDefault)
        let name = NSTextField(labelWithString: command.name)
        name.lineBreakMode = .byTruncatingTail
        name.widthAnchor.constraint(equalToConstant: Self.nameWidth).isActive = true
        let line = NSTextField(labelWithString: command.command)
        line.font = .monospacedSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .regular)
        line.textColor = .secondaryLabelColor
        line.lineBreakMode = .byTruncatingTail
        line.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let cell = CommandRow(views: [check, name, line])
        cell.showsOutside(shownStandings[row])
        cell.spacing = Self.cellSpacing
        let isMissing = command.text.programs.contains(where: shownMissing.contains)
        cell.alphaValue = isMissing ? Self.dimmed : 1
        return cell
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        let row = table.selectedRow
        guard shown.indices.contains(row), shown[row].id != selection else { return }
        choose(shown[row].id)
    }

    func tableView(_ tableView: NSTableView, pasteboardWriterForRow row: Int)
        -> (any NSPasteboardWriting)?
    {
        let item = NSPasteboardItem()
        item.setString(String(row), forType: Self.dragType)
        return item
    }

    func tableView(
        _ tableView: NSTableView, validateDrop info: any NSDraggingInfo, proposedRow row: Int,
        proposedDropOperation dropOperation: NSTableView.DropOperation
    ) -> NSDragOperation {
        guard info.draggingSource as? NSTableView === table else { return [] }
        tableView.setDropRow(row, dropOperation: .above)
        return .move
    }

    func tableView(
        _ tableView: NSTableView, acceptDrop info: any NSDraggingInfo, row: Int,
        dropOperation: NSTableView.DropOperation
    ) -> Bool {
        guard
            let text = info.draggingPasteboard.pasteboardItems?.first?.string(
                forType: Self.dragType),
            let from = Int(text)
        else { return false }
        settings.customCommands.move(fromOffsets: [from], toOffset: row)
        return true
    }
}
