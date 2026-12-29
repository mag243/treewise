import TreewiseCore
import TreewiseUI
import UIKit

/// What the list shows of a search (ADR 0202, ADR 0212): each result's folder, and a result
/// shown in its own folder.
extension FolderCollectionCoordinator {
    /// Where a search's result is, from the folder searched; `nil` in a folder's own list.
    func place(of item: FileItem) -> String? {
        guard let content, content.showsResults, let searched = content.folder?.id,
            let folder = item.parentID
        else { return nil }
        return ResultPlace.text(of: folder, below: searched) ?? String(localized: "This Folder")
    }

    /// Brings the item asked for into sight, once the list holds it.
    func reveal(for content: FolderCollection, in view: UICollectionView) {
        guard let request = content.revealRequest,
            let index = content.items.firstIndex(where: { $0.id == request })
        else { return }
        // After this update, as SwiftUI takes no change of the state during one.
        DispatchQueue.main.async {
            guard index < view.numberOfItems(inSection: 0) else { return }
            view.scrollToItem(
                at: IndexPath(item: index, section: 0), at: .centeredVertically, animated: false)
            content.browser.revealRequest = nil
        }
    }
}
