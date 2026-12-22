import AppKit
import TreewiseCore
import TreewiseModuleInterface

/// The marks of files with a proposal that is ready, before their names (ADR 0188).
extension FileTableCoordinator {
    /// Takes the proposals of the folder shown, and marks the rows that have a view, without
    /// reloading a row that may be being renamed.
    func showSmartFiling(_ smartFiling: [FileItem.ID: SmartFilingSureness], in table: NSTableView) {
        guard self.smartFiling != smartFiling else { return }
        self.smartFiling = smartFiling
        table.enumerateAvailableRowViews { _, row in
            guard items.indices.contains(row) else { return }
            let cell = table.view(atColumn: 0, row: row, makeIfNecessary: false)
            showSmartFiling(of: items[row], in: cell as? FileNameCell)
        }
    }

    /// Marks one row. Every row of a folder with proposals keeps room for a mark, so the
    /// names stay in line.
    func showSmartFiling(of item: FileItem, in cell: FileNameCell?) {
        cell?.showSmartFiling(smartFiling[item.id], keepsRoom: !smartFiling.isEmpty)
    }
}
