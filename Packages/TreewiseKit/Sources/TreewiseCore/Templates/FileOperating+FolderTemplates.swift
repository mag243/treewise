/// What making a template's folders did (ADR 0091).
public struct FolderTemplateOutcome: Sendable {
    /// The change, whose undo puts the folders made in the Trash: one step for Undo.
    public let result: OperationResult
    /// How many folders were made.
    public let madeCount: Int
    /// The folders left out because an item that is no folder has their name, by their path
    /// below the folder the tree was made in.
    public let leftOut: [[String]]
    /// The folders made, by their path below the folder the tree was made in, the tree's
    /// root first, for giving them their name settings (ADR 0101).
    public let made: [[String]: FileItem.ID]
}

extension FileSystemProviding {
    /// What a folder holds along `tree`: its items, and those of each folder the tree goes
    /// into, as far as the tree goes. Hidden folders count as folders, as they are on disk.
    public func folderContents(for tree: FolderTree, in folder: FileItem.ID) async throws
        -> FolderContents
    {
        let items = try await contents(of: folder)
        var folders: [String: FolderContents] = [:]
        var files: Set<String> = []
        for item in items {
            guard item.kind == .folder else {
                files.insert(item.name)
                continue
            }
            let below = tree.folders.first {
                ConflictResolver.comparisonKey($0.name) == ConflictResolver.comparisonKey(item.name)
            }
            if let below {
                folders[item.name] = try await folderContents(for: below, in: item.id)
            } else {
                folders[item.name] = FolderContents()
            }
        }
        return FolderContents(folders: folders, files: files)
    }

    /// What making `tree` at `place` comes to, beside what is there now. A folder filled is
    /// read itself, as the folder above it may be out of reach (ADR 0045).
    public func folderTemplatePlan(making tree: FolderTree, at place: FolderTemplatePlace)
        async throws -> FolderTemplatePlan
    {
        let there =
            switch place {
            case .inside(let folder):
                try await folderContents(for: FolderTree(name: "", folders: [tree]), in: folder)
            case .filling(let folder):
                FolderContents(folders: [
                    tree.name: try await folderContents(for: tree, in: folder.id)
                ])
            }
        return FolderTemplatePlan(making: tree, in: there)
    }
}

extension FileOperating {
    /// Makes the folders of `tree` that `folder` lacks, its root among them, as
    /// `FolderTemplatePlan` plans them against what is there now: nothing is replaced or
    /// moved. Undo puts every folder made in the Trash, as one step.
    ///
    /// A folder that cannot be made ends it, with those made before it in the result's undo.
    ///
    /// Precondition: `tree` has passed `FolderTree.check()`.
    ///
    /// - Throws: when no folder was made yet.
    public func createFolders(making tree: FolderTree, at place: FolderTemplatePlace) async throws
        -> FolderTemplateOutcome
    {
        let plan = try await folderTemplatePlan(making: tree, at: place)
        var making =
            switch place {
            case .inside(let folder): MakingFolders(ids: [[]: folder])
            case .filling(let folder): MakingFolders(ids: [[tree.name]: folder.id])
            }
        var failure: FileSystemError?
        do {
            for entry in plan.entries { try await make(entry, of: plan, in: &making) }
        } catch {
            guard !making.made.isEmpty else { throw error }
            failure = FileSystemError(error)
        }
        return FolderTemplateOutcome(
            result: OperationResult(
                items: making.topmost, undo: .trash(making.topmost.map(\.id)), failure: failure),
            madeCount: making.made.count, leftOut: plan.leftOut, made: making.made)
    }

    private func make(
        _ entry: FolderTemplatePlan.Entry, of plan: FolderTemplatePlan,
        in making: inout MakingFolders
    ) async throws {
        let parentPath = Array(entry.path.dropLast())
        guard let parent = making.ids[parentPath], let name = entry.path.last else { return }
        switch entry.state {
        case .new:
            try Task.checkCancellation()
            let folder = try await createFolder(in: parent, named: name)
            making.ids[entry.path] = folder.id
            making.made[entry.path] = folder.id
            if !plan.isNew(parentPath) { making.topmost.append(folder) }
        case .existing:
            making.ids[entry.path] = try await contents(of: parent).first {
                $0.kind == .folder && $0.name == name
            }?.id
        case .leftOut:
            return
        }
    }
}

/// The folders of a template as they are made: by their path, and those not in another one made.
private struct MakingFolders {
    var ids: [[String]: FileItem.ID]
    var topmost: [FileItem] = []
    var made: [[String]: FileItem.ID] = [:]
}

extension FolderTemplatePlan {
    /// Whether the folder at `path` is one the plan makes.
    func isNew(_ path: [String]) -> Bool {
        entries.contains { $0.path == path && $0.state == .new }
    }
}
