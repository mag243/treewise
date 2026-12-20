import AppKit
import TreewiseCore

/// The disclosure triangles of the tree's folders (ADR 0108).
extension SidebarCoordinator {
    /// Takes the disclosure triangle off the rows whose folder turns out to hold no
    /// subfolders, where that is known without a costly reading (ADR 0108). During a drag a
    /// row is redrawn only once it ends, as a redrawn row loses the drop on it.
    func dropTriangles(of nodes: [SidebarNode]) async {
        guard let subfolderPresence else { return }
        for node in nodes where node.children == nil {
            guard let folder = node.item,
                await subfolderPresence(folder.id) == .absent, node.children == nil
            else { continue }
            node.children = []
            if springLoading.isDragging {
                redrawnAfterDrag.append(node)
            } else {
                outline?.reloadItem(node)
            }
        }
    }
}
