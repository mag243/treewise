import AppKit
import TreewiseCore

/// Renaming in the icon view, through its `NameFieldRenamer`, as in the list.
extension FileGridCoordinator {
    /// Scrolls to a tile and lays out what comes into view, because the grid
    /// has no tile for an item out of view. A tile in view stays where it is.
    func reveal(index: Int) {
        guard let grid, items.indices.contains(index) else { return }
        grid.layoutSubtreeIfNeeded()
        let path = IndexPath(item: index, section: 0)
        guard let frame = grid.layoutAttributesForItem(at: path)?.frame else { return }
        grid.scrollToVisible(frame)
        grid.layoutSubtreeIfNeeded()
    }

    func beginRename(index: Int, suggests: Bool = false) {
        reveal(index: index)
        guard let grid, items.indices.contains(index), items[index].canBeRenamedOrTrashed,
            let tile = grid.item(at: IndexPath(item: index, section: 0)) as? FileGridItem,
            let field = tile.textField
        else { return }
        renamer.begin(items[index], in: field, suggests: suggests)
    }

    /// Whether `view` is shown once the name being typed is done (`NameFieldRenamer.holds`).
    func waitsForName(before view: FileGridContent) -> Bool {
        renamer.holds(
            showing: view.items, ofSameFolder: view.folder?.id == folder?.id,
            startsRename: view.renameRequest != nil
        ) { [weak self] in self?.update(with: view) }
    }

    /// Starts the rename the state asks for, once the view shows its item.
    func startRename(askedForBy view: FileGridContent) {
        guard let request = view.renameRequest, items.contains(where: { $0.id == request })
        else { return }
        let suggests = view.actions.renameStarted()
        DispatchQueue.main.async { [weak self] in
            guard let self, let index = items.firstIndex(where: { $0.id == request }) else {
                return
            }
            beginRename(index: index, suggests: suggests)
        }
    }
}
