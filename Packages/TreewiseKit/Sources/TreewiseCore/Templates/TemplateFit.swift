/// Whether an existing folder has a template's structure, for the user to let it follow the
/// template (ADR 0199).
extension FolderTemplate {
    /// Whether `folder` holds every folder of the template, at every depth, and its name can
    /// be the root's. More folders may be in it. A template of a root alone fits nothing.
    public func fits(_ folder: FolderTree) -> Bool {
        !root.folders.isEmpty && canBeNamed(folder.name) && foldersLacking(in: folder).isEmpty
    }

    /// Whether a root with fields can have made `name`: a year for `{year}` alone, the same
    /// name for a root without fields, and any name for other fields.
    public func canBeNamed(_ name: String) -> Bool {
        if isRootedAtYear { return YearFolders.year(named: name) != nil }
        if FolderTree(name: root.name).fields.isEmpty { return FolderTree.isSame(root.name, name) }
        return true
    }

    /// The folders below `root`, a folder on disk, that the template has a pattern for, each
    /// with its name settings.
    public func namedFolders(below root: FileItem.ID) -> [(FileItem.ID, FolderNameSettings)] {
        let year = YearFolders.year(of: root)
        return self.root.namesByPath.filter { $0.value.pattern != nil }.flatMap { path, names in
            self.root.folders(below: root, madeBy: Array(path.dropFirst()), year).map {
                ($0, names)
            }
        }
    }

    /// The names of the folders of `folder` that the template has a pattern for, in order.
    public func namedFolders(in folder: FolderTree) -> [String] {
        let year = YearFolders.year(named: folder.name)
        return folder.paths.filter { path in
            root.path(ofDiskPath: path, year: year).flatMap(root.folder(at:))?.names?.pattern != nil
        }.map { $0.last ?? folder.name }.sorted()
    }

    /// The folders of the template `folder` lacks, by their paths below it as the template
    /// would name them; one that is missing is given without the folders in it.
    public func foldersLacking(in folder: FolderTree) -> [[String]] {
        let year = YearFolders.year(named: folder.name)
        return root.folders.flatMap { $0.made(with: FolderTemplateValues(year: year)) }
            .flatMap { $0.lacking(in: folder.folders, above: []) }
    }
}

extension FolderTree {
    /// The path of the folder and of every folder in it, below it.
    fileprivate var paths: [[String]] {
        [[]] + folders.flatMap { folder in folder.paths.map { [folder.name] + $0 } }
    }

    fileprivate func lacking(in there: [FolderTree], above: [String]) -> [[String]] {
        guard let same = there.first(where: { Self.isSame($0.name, name) }) else {
            return [above + [name]]
        }
        return folders.flatMap { $0.lacking(in: same.folders, above: above + [same.name]) }
    }
}
