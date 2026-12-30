/// Where a template's folders are made.
public enum FolderTemplatePlace: Hashable, Sendable {
    /// The root is made inside this folder.
    case inside(FileItem.ID)
    /// This folder, already there, is filled under its own name: only the folders below
    /// the root are made, as for a year's folder or the bar (ADR 0095, ADR 0097).
    case filling(FileItem)

    /// The folder that `tree`'s root is once its folders are made here.
    public func root(of tree: FolderTree) -> FileItem.ID {
        switch self {
        case .inside(let folder): FileItem.ID(folder.rawValue + "/" + tree.name)
        case .filling(let folder): folder.id
        }
    }
}
