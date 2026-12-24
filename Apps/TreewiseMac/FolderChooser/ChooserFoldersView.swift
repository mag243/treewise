import AppKit
import TreewiseCore
import TreewiseFileSystem
import TreewiseUI

/// The folders to choose from (ADR 0204): the path of the folder shown and those in it, or
/// the places. A click selects one, a double-click or → goes in. A new folder is named in
/// its row.
@MainActor
final class ChooserFoldersView: ChooserColumn, NSTableViewDataSource, NSTableViewDelegate,
    NSTextFieldDelegate
{
    private let model: FolderChooserModel
    private let table = ChooserFoldersTable()
    private let operations = FileOperationRunner(locations: LaunchOptions.locations)
    private lazy var path = AddressPath(
        go: { [weak self] in self?.show($0) }, edit: { [weak self] in self?.startTyping() })
    private let empty = NSTextField(labelWithString: String(localized: "No folders in here"))
    private var rows: [FileItem] = []
    private var dimmed: Set<FileItem.ID> = []
    private var naming: FileItem?
    /// Called when the part after the path is clicked.
    var startTyping: () -> Void = {}

    /// - Parameter hasPlaces: whether Places… stands before the path, where no list of them
    ///   is beside the folders.
    init(model: FolderChooserModel, hasPlaces: Bool) {
        self.model = model
        super.init(frame: .zero)
        orientation = .vertical
        alignment = .leading
        spacing = SheetLayout.spacing / 2
        let places = LinkButton(String(localized: "Places")) { model.showPlaces() }
        let way = NSStackView(views: hasPlaces ? [places, path] : [path])
        way.distribution = .fill
        let list = ChooserList.scroll(table, label: String(localized: "Where to"))
        table.setAccessibilityIdentifier("folderChooserFolders")
        table.allowsEmptySelection = true
        table.dataSource = self
        table.delegate = self
        table.target = self
        table.doubleAction = #selector(goIn)
        table.goIn = { [weak self] in self?.goIn() }
        empty.textColor = .secondaryLabelColor
        empty.translatesAutoresizingMaskIntoConstraints = false
        setViews([way, list], in: .top)
        // Beside the list and not in it: a scroll view lays out what it holds itself.
        addSubview(empty)
        for view in [way, list] {
            view.widthAnchor.constraint(equalTo: widthAnchor).isActive = true
        }
        NSLayoutConstraint.activate([
            empty.centerXAnchor.constraint(equalTo: list.centerXAnchor),
            empty.centerYAnchor.constraint(equalTo: list.centerYAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    func update() {
        path.show(
            model.showsPlaces ? [] : FolderPath.crumbs(of: model.shown, locations: model.locations),
            drop: { _, _, _ in })
        let now = model.showsPlaces ? model.favorites + model.locations : model.folders
        let dim = Set(now.map(\.id).filter(model.isDimmed))
        if now != rows || dim != dimmed {
            rows = now
            dimmed = dim
            table.reloadData()
        }
        empty.isHidden = !rows.isEmpty
        if let index = rows.firstIndex(where: { $0.id == model.selected }) {
            if table.selectedRow != index {
                table.selectRowIndexes([index], byExtendingSelection: false)
                table.scrollRowToVisible(index)
            }
        } else if table.selectedRow >= 0 {
            table.deselectAll(nil)
        }
    }

    private func show(_ folder: FileItem.ID) { Task { await model.show(folder) } }

    @objc private func goIn() {
        guard rows.indices.contains(table.selectedRow) else { return }
        show(rows[table.selectedRow].id)
    }

    // MARK: New Folder

    /// Makes a folder in the one shown and has it named.
    func makeFolder() {
        let shown = model.shown
        Task {
            do {
                let made = try await operations.createUntitledFolder(in: shown, locale: .current)
                guard let folder = made.items.first else { return }
                await model.show(shown)
                name(folder)
            } catch { tell(error) }
        }
    }

    private func name(_ folder: FileItem) {
        naming = folder
        model.select(folder.id)
        update()
        guard let row = rows.firstIndex(where: { $0.id == folder.id }) else { return }
        table.reloadData(forRowIndexes: [row], columnIndexes: [0])
        table.layoutSubtreeIfNeeded()
        let field = (table.view(atColumn: 0, row: row, makeIfNecessary: true) as? NSStackView)?
            .arrangedSubviews.compactMap { $0 as? NSTextField }.first
        window?.makeFirstResponder(field)
        field?.currentEditor()?.selectAll(nil)
    }

    /// Return ends the naming alone, without the sheet's button, and Escape keeps the name
    /// the folder was made with, without closing the sheet.
    func control(
        _ control: NSControl, textView: NSTextView, doCommandBy command: Selector
    ) -> Bool {
        switch command {
        case #selector(NSResponder.insertNewline(_:)): break
        case #selector(NSResponder.cancelOperation(_:)): textView.string = naming?.name ?? ""
        default: return false
        }
        window?.makeFirstResponder(table)
        return true
    }

    func controlTextDidEndEditing(_ notification: Notification) {
        guard let folder = naming, let field = notification.object as? NSTextField else { return }
        naming = nil
        let name = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let shown = model.shown
        Task {
            var kept = folder
            if !name.isEmpty, name != folder.name {
                do {
                    let result = try await operations.rename(folder, to: name)
                    kept = result.items.first ?? folder
                } catch { tell(error) }
            }
            await model.show(shown)
            model.select(kept.id)
            window?.makeFirstResponder(table)
        }
    }

    private func tell(_ error: any Error) {
        guard let window else { return }
        let alert = NSAlert()
        alert.messageText = FailureMessage.text(for: FileSystemError(error), locale: .current)
        alert.beginSheetModal(for: window)
    }

    // MARK: The table

    func numberOfRows(in tableView: NSTableView) -> Int { rows.count }

    func tableView(_ tableView: NSTableView, shouldSelectRow row: Int) -> Bool {
        !dimmed.contains(rows[row].id)
    }

    func tableView(_ tableView: NSTableView, viewFor column: NSTableColumn?, row: Int) -> NSView? {
        let folder = rows[row]
        let view = ChooserList.row(folder, isDimmed: dimmed.contains(folder.id))
        if folder.id == naming?.id,
            let name = (view as? NSStackView)?.arrangedSubviews.last as? NSTextField
        {
            name.isEditable = true
            name.delegate = self
            name.setAccessibilityIdentifier("folderChooserNewName")
        }
        return view
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        let row = table.selectedRow
        let folder = rows.indices.contains(row) ? rows[row].id : nil
        if folder != model.selected { model.select(folder) }
    }
}

/// A list of folders in which → goes into the one selected.
@MainActor
private final class ChooserFoldersTable: NSTableView {
    var goIn: () -> Void = {}

    override func keyDown(with event: NSEvent) {
        if event.keyCode == KeyCode.rightArrow { goIn() } else { super.keyDown(with: event) }
    }
}
