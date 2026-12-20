import AppKit
import TreewiseCore

/// The downloads running from the cloud, in the rows of the list (ADR 0051).
extension FileTableCoordinator {
    /// Shows the downloads in the rows that have a view, those on screen and those AppKit
    /// keeps ready beside them, without reloading a row that may be being renamed; a row
    /// made later reads them when it is shown.
    func showDownloads(_ downloads: [FileItem.ID: Double], in table: NSTableView) {
        guard self.downloads != downloads else { return }
        self.downloads = downloads
        table.enumerateAvailableRowViews { _, row in
            guard items.indices.contains(row), items[row].isOnlyOnline else { return }
            let item = items[row]
            let cell = table.view(atColumn: 0, row: row, makeIfNecessary: false)
            (cell as? FileNameCell)?.showCloudStatus(
                isOnlyOnline: item.isOnlyOnline, download: downloads[item.id])
        }
    }
}
