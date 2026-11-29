import AppKit
import TreewiseCore
import TreewiseUI

/// The left side of a history window (ADR 0153): Uncommitted changes on top when there are
/// any, the commits newest first with a band where the item was renamed, and a line
/// saying git still reads, there are no commits, or why the history could not be read.
@MainActor
final class HistoryCommitList: NSObject, NSTableViewDataSource, NSTableViewDelegate {
    /// What a row of the list shows.
    enum Row: Equatable {
        case uncommitted
        case commit(GitCommit)
        case rename(String)
        case note(String)
    }

    private static let commitHeight: CGFloat = 40
    private static let noteHeight: CGFloat = 24

    let scroll = NSScrollView()
    private let table = NSTableView()
    private let choose: (FileHistorySelection) -> Void
    private var rows: [Row] = []
    private var subjectName = ""
    /// While the list is shown anew, the table's selection is not the user's choice.
    private var isShowing = false

    init(choose: @escaping (FileHistorySelection) -> Void) {
        self.choose = choose
        super.init()
        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("commit"))
        table.addTableColumn(column)
        table.headerView = nil
        table.style = .plain
        table.usesAlternatingRowBackgroundColors = false
        table.allowsEmptySelection = true
        table.dataSource = self
        table.delegate = self
        table.menu = NSMenu()
        table.menu?.delegate = self
        table.setAccessibilityIdentifier("historyCommits")
        scroll.documentView = table
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.borderType = .noBorder
    }

    /// The commit of the row the menu or the selection is on.
    var chosenCommit: GitCommit? {
        commit(at: table.selectedRow)
    }

    /// Shows what `model` holds and selects what it chose.
    func show(_ model: FileHistoryModel) {
        subjectName = model.subject.name
        let wanted = Self.rows(of: model)
        isShowing = true
        defer { isShowing = false }
        if wanted != rows {
            rows = wanted
            table.reloadData()
        }
        let index = rows.firstIndex { row in
            switch (row, model.selection) {
            case (.uncommitted, .uncommitted): true
            case (.commit(let commit), .commit(let id)): commit.id == id
            default: false
            }
        }
        if let index {
            if table.selectedRow != index {
                table.selectRowIndexes([index], byExtendingSelection: false)
            }
        } else {
            table.deselectAll(nil)
        }
    }

    private static func rows(of model: FileHistoryModel) -> [Row] {
        var rows: [Row] = model.uncommitted == nil ? [] : [.uncommitted]
        for commit in model.commits {
            if let band = HistoryText.rename(of: commit) { rows.append(.rename(band)) }
            rows.append(.commit(commit))
        }
        if let failure = model.failure {
            rows.append(.note(FailureMessage.text(for: failure, locale: .autoupdatingCurrent)))
        } else if model.isReading {
            rows.append(.note(String(localized: "Reading older commits…")))
        } else if model.commits.isEmpty {
            rows.append(.note(String(localized: "No commits yet")))
        }
        return rows
    }

    private func commit(at index: Int) -> GitCommit? {
        guard rows.indices.contains(index), case .commit(let commit) = rows[index] else {
            return nil
        }
        return commit
    }

    // MARK: - NSTableViewDataSource, NSTableViewDelegate

    func numberOfRows(in tableView: NSTableView) -> Int { rows.count }

    func tableView(_ tableView: NSTableView, heightOfRow row: Int) -> CGFloat {
        switch rows[row] {
        case .uncommitted, .commit: Self.commitHeight
        case .rename, .note: Self.noteHeight
        }
    }

    func tableView(_ tableView: NSTableView, shouldSelectRow row: Int) -> Bool {
        switch rows[row] {
        case .uncommitted, .commit: true
        case .rename, .note: false
        }
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int)
        -> NSView?
    {
        switch rows[row] {
        case .uncommitted:
            HistoryCommitCell(
                title: String(localized: "Uncommitted changes"),
                detail: String(localized: "\(subjectName), on disk"), isItalic: true)
        case .commit(let commit):
            HistoryCommitCell(
                title: commit.subject, detail: HistoryText.byline(of: commit), isItalic: false)
        case .rename(let text), .note(let text):
            HistoryCommitCell(note: text)
        }
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        guard !isShowing else { return }
        let index = table.selectedRow
        guard rows.indices.contains(index) else { return }
        switch rows[index] {
        case .uncommitted: choose(.uncommitted)
        case .commit(let commit): choose(.commit(commit.id))
        case .rename, .note: break
        }
    }
}

extension HistoryCommitList: NSMenuDelegate {
    /// Copy Hash and Copy Message, for the commit the click was on.
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        guard let commit = commit(at: table.clickedRow) else { return }
        menu.addItem(
            ClosureMenuItem(String(localized: "Copy Hash"), symbol: "number") {
                Self.copy(commit.id)
            })
        menu.addItem(
            ClosureMenuItem(String(localized: "Copy Message"), symbol: "text.quote") {
                Self.copy(commit.message)
            })
    }

    static func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}
