import TreewiseCore

/// The folders a typed path leads to (ADR 0208): the one it names with those in it, or
/// those that complete a name not finished.
@MainActor
struct TypedFolders {
    /// A folder found, with what the text becomes when it is filled in.
    struct Found {
        let id: FileItem.ID
        /// The folder it is listed in; nil for the one the path names.
        let parent: FileItem.ID?
        let filledIn: String
    }

    let home: String
    /// The folders in a folder, in the order they are listed.
    let subfolders: (FileItem.ID) async -> [FileItem]
    let isFolder: (FileItem.ID) async -> Bool

    /// What `text` leads to from the folder `current`, the named folder first.
    func found(for text: String, current: String) async -> [Found] {
        let (folders, name) = TypedPath.cut(text)
        guard
            let path = TypedPath.resolve(
                folders.isEmpty ? "." : folders, home: home, current: current)
        else { return [] }
        let parent = FileItem.ID(path)
        if name.isEmpty {
            guard await isFolder(parent) else { return [] }
            return await whole(parent, filledIn: folders)
        }
        let siblings = await subfolders(parent)
        if let same = Self.named(name, in: siblings) {
            return await whole(same.id, filledIn: folders + same.name + "/")
        }
        // A hidden folder is not listed and can still be named.
        if let named = TypedPath.resolve(text, home: home, current: current).map({
            FileItem.ID($0)
        }), await isFolder(named) {
            return await whole(named, filledIn: folders + name + "/")
        }
        return Self.listed(
            siblings.filter { TypedPath.starts($0.name, with: name) }, in: parent, after: folders)
    }

    /// `folder`, then the folders in it.
    private func whole(_ folder: FileItem.ID, filledIn: String) async -> [Found] {
        [Found(id: folder, parent: nil, filledIn: filledIn)]
            + Self.listed(await subfolders(folder), in: folder, after: filledIn)
    }

    private static func listed(
        _ items: [FileItem], in parent: FileItem.ID, after folders: String
    ) -> [Found] {
        items.map { Found(id: $0.id, parent: parent, filledIn: folders + $0.name + "/") }
    }

    /// The folder called `name`, in the case typed or else in any.
    private static func named(_ name: String, in items: [FileItem]) -> FileItem? {
        items.first { $0.name == name }
            ?? items.first { $0.name.compare(name, options: .caseInsensitive) == .orderedSame }
    }
}
