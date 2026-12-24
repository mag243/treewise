import TreewiseCore
import TreewiseUI

/// The Folder column of a search's results (ADR 0202).
extension FileTableCoordinator {
    /// The way from the folder searched to a result's folder.
    func place(of item: FileItem) -> String {
        guard let searchedFolder, let folder = item.parentID else { return "" }
        return ResultPlace.text(of: folder, below: searchedFolder)
            ?? String(localized: "This Folder")
    }
}
