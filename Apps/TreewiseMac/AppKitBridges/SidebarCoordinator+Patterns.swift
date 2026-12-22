import AppKit
import TreewiseCore
import TreewiseUI

/// The mark of a folder's own name pattern in the tree (ADR 0195).
extension SidebarCoordinator {
    /// The marks on a folder's icon.
    func marks(of folder: FileItem.ID) -> IconMarks {
        IconMarks(git: gitState(folder), pattern: folderPatterns[folder])
    }

    /// Takes the patterns and shows them in the rows on screen; a row made later reads its
    /// own when it is shown.
    func showPatterns(with view: SidebarContent) {
        lookForPattern = view.lookForPattern
        guard folderPatterns != view.folderPatterns else { return }
        folderPatterns = view.folderPatterns
        outline?.enumerateAvailableRowViews { _, row in
            guard let node = outline?.item(atRow: row) as? SidebarNode,
                case .item(let folder) = node.content
            else { return }
            let cell = outline?.view(atColumn: 0, row: row, makeIfNecessary: false)
            (cell as? SidebarCell)?.marks = marks(of: folder.id)
        }
    }
}
