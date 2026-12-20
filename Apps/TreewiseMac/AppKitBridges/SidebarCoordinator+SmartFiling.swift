import AppKit
import TreewiseCore

/// How many files can be filed in a watched folder, at its row's end (ADR 0188).
extension SidebarCoordinator {
    /// Takes the counts and shows them in the rows on screen; a row made later reads its
    /// count when it is shown.
    func showSmartFilingCounts(_ counts: [FileItem.ID: Int]) {
        guard smartFilingCounts != counts else { return }
        smartFilingCounts = counts
        outline?.enumerateAvailableRowViews { _, row in
            guard let node = outline?.item(atRow: row) as? SidebarNode,
                case .item(let folder) = node.content
            else { return }
            let cell = outline?.view(atColumn: 0, row: row, makeIfNecessary: false)
            (cell as? SidebarCell)?.smartFilingCount = counts[folder.id] ?? 0
        }
    }
}
