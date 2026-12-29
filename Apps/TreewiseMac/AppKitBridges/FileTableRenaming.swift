import AppKit
import TreewiseCore

/// Renaming in the list, through its `NameFieldRenamer`.
extension FileTableCoordinator {
    func beginRename(row: Int, suggests: Bool = false) {
        guard let table, items.indices.contains(row) else { return }
        table.scrollRowToVisible(row)
        guard items[row].canBeRenamedOrTrashed,
            let cell = table.view(atColumn: 0, row: row, makeIfNecessary: true) as? NSTableCellView,
            let field = cell.textField
        else { return }
        renamer.begin(items[row], in: field, suggests: suggests)
    }

    /// Whether `view` is shown once the name being typed is done (`NameFieldRenamer.holds`).
    func waitsForName(before view: FileTableContent) -> Bool {
        renamer.holds(
            showing: view.items, ofSameFolder: view.folder?.id == folder?.id,
            startsRename: view.renameRequest != nil
        ) { [weak self] in self?.update(with: view) }
    }

    /// Starts the rename the state asks for, once the view shows its item.
    func startRename(askedForBy view: FileTableContent) {
        guard let request = view.renameRequest, items.contains(where: { $0.id == request })
        else { return }
        let suggests = view.actions.renameStarted()
        DispatchQueue.main.async { [weak self] in
            guard let self, let row = items.firstIndex(where: { $0.id == request }) else { return }
            beginRename(row: row, suggests: suggests)
        }
    }
}
