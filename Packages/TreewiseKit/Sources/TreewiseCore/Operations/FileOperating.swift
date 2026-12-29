import Foundation

/// Called before each file of an item is copied and while it copies, with the
/// file's name and the bytes of the item copied so far (ADR 0021, ADR 0026).
public typealias FileCopyProgress = @Sendable (_ file: String, _ copiedBytes: Int64) -> Void

/// Changes files: moves, copies, renames, creates folders and uses the Trash
/// (ADR 0018). Every change returns the record that undoes it.
public protocol FileOperating: FileSystemProviding {
    /// Lists a folder's items by name, for conflict checks.
    func itemsByName(in folder: FileItem.ID) async throws -> [String: FileItem]
    /// The bytes an item holds: a file's size, or the sum of a folder's files.
    func byteCount(of item: FileItem) async throws -> Int64
    /// Copies an item into a folder under a name; the copy is complete or absent.
    /// `onFile` hears of every file as it copies; `control` pauses and stops it,
    /// a stop throwing `FileSystemError.cancelled`.
    func copy(
        _ item: FileItem, into folder: FileItem.ID, as name: String,
        onFile: @escaping FileCopyProgress, control: TransferControl
    ) async throws -> FileItem
    /// Moves an item into a folder under a name, which may rename it. A move to
    /// another volume copies, reporting to `onFile` and following `control`.
    func move(
        _ item: FileItem, into folder: FileItem.ID, as name: String,
        onFile: @escaping FileCopyProgress, control: TransferControl
    ) async throws -> FileItem
    /// Moves an item to the Trash.
    func trash(_ id: FileItem.ID) async throws -> TrashedItem
    /// Moves an item to the Trash, also a locked one, for Undo: the copy of a locked file is
    /// locked too, and Undo takes away what Treewise made.
    func trashEvenLocked(_ id: FileItem.ID) async throws -> TrashedItem
    /// Deletes an item for good, a folder with everything in it, as the user confirmed
    /// where its location has no Trash (ADR 0128). It cannot be undone.
    func deletePermanently(_ id: FileItem.ID) async throws
    /// Puts an item back from the Trash where it was.
    func restore(_ trashed: TrashedItem) async throws -> FileItem
    /// Creates an empty folder.
    func createFolder(in folder: FileItem.ID, named name: String) async throws -> FileItem
}

extension FileOperating {
    /// Where nothing is locked, the same as `trash`.
    public func trashEvenLocked(_ id: FileItem.ID) async throws -> TrashedItem {
        try await trash(id)
    }

    /// Copies an item into a folder under a name, without reporting its files.
    public func copy(_ item: FileItem, into folder: FileItem.ID, as name: String) async throws
        -> FileItem
    {
        try await copy(
            item, into: folder, as: name, onFile: { _, _ in }, control: TransferControl())
    }

    /// Moves an item into a folder under a name, without reporting its files.
    public func move(_ item: FileItem, into folder: FileItem.ID, as name: String) async throws
        -> FileItem
    {
        try await move(
            item, into: folder, as: name, onFile: { _, _ in }, control: TransferControl())
    }

    /// Moves or copies items into a folder (`TransferRunner`).
    @discardableResult
    public func transfer(
        _ items: [FileItem], to folder: FileItem.ID, mode: TransferMode,
        resolver: any ConflictResolving,
        progress: @escaping @Sendable (OperationProgress) -> Void = { _ in },
        control: TransferControl = TransferControl()
    ) async throws -> OperationResult {
        try await TransferRunner(
            operations: self, resolver: resolver, progress: progress, control: control
        )
        .run(items, to: folder, mode: mode)
    }

    /// Renames an item within its folder.
    ///
    /// - Throws: `invalidName` for a name `FolderNaming` rejects, `alreadyExists`
    ///   when another item has the name.
    @discardableResult
    public func rename(_ item: FileItem, to name: String) async throws -> OperationResult {
        guard FileName.isValid(name) else { throw FileSystemError.invalidName(name) }
        let folder = try await ensureNameFree(name, for: item)
        let renamed = try await move(item, into: folder, as: name)
        return OperationResult(
            items: [renamed],
            undo: .relocate([Relocation(item: renamed.id, folder: folder, name: item.name)]),
            handled: [item.id])
    }

    /// The folder of `item`, once no other item there has `name`.
    ///
    /// - Throws: `notWritable` for an item without a folder, `alreadyExists` when another
    ///   item has the name.
    func ensureNameFree(_ name: String, for item: FileItem) async throws -> FileItem.ID {
        guard let folder = item.parentID else { throw FileSystemError.notWritable(item.id) }
        let key = ConflictResolver.comparisonKey(name)
        let taken = try await itemsByName(in: folder).values.contains {
            $0.id != item.id && ConflictResolver.comparisonKey($0.name) == key
        }
        guard !taken else { throw FileSystemError.alreadyExists(item.id) }
        return folder
    }

    /// Creates a folder named "untitled folder" (numbered when taken) in `folder`.
    @discardableResult
    public func createUntitledFolder(in folder: FileItem.ID, locale: Locale) async throws
        -> OperationResult
    {
        let name = FolderNaming.newFolderName(
            among: try await itemsByName(in: folder).keys, locale: locale)
        let created = try await createFolder(in: folder, named: name)
        return OperationResult(items: [created], undo: .trash([created.id]))
    }

    /// Creates a folder named `name` in `folder`, as the user typed it before it was made
    /// (ADR 0130).
    ///
    /// - Throws: `invalidName` for a name `FileName` rejects, `alreadyExists` when an item
    ///   in `folder` has the name.
    @discardableResult
    public func createFolder(named name: String, in folder: FileItem.ID) async throws
        -> OperationResult
    {
        guard FileName.isValid(name) else { throw FileSystemError.invalidName(name) }
        let key = ConflictResolver.comparisonKey(name)
        if let taken = try await itemsByName(in: folder).values.first(where: {
            ConflictResolver.comparisonKey($0.name) == key
        }) {
            throw FileSystemError.alreadyExists(taken.id)
        }
        let created = try await createFolder(in: folder, named: name)
        return OperationResult(items: [created], undo: .trash([created.id]))
    }

    /// Moves items to the Trash. One that cannot go there ends it, with those before it in
    /// the Trash and in the result's undo record.
    ///
    /// - Throws: when the first item cannot go there, so nothing changed.
    @discardableResult
    public func moveToTrash(_ ids: [FileItem.ID]) async throws -> OperationResult {
        try await moveToTrash(ids) { try await trash($0) }
    }

    private func moveToTrash(
        _ ids: [FileItem.ID], _ trash: (FileItem.ID) async throws -> TrashedItem
    ) async throws -> OperationResult {
        var trashed: [TrashedItem] = []
        let failure = try await each(ids) { id in
            try Task.checkCancellation()
            trashed.append(try await trash(id))
        }
        return OperationResult(
            items: [], undo: .restore(trashed), handled: trashed.map(\.originalID),
            failure: failure)
    }

    /// Runs `body` for each element, up to the first that fails.
    ///
    /// - Returns: what ended it, or nil when every element was done.
    /// - Throws: the error of the first element, as nothing was done then.
    private func each<Element>(
        _ elements: [Element], _ body: (Element) async throws -> Void
    ) async throws -> FileSystemError? {
        for (index, element) in elements.enumerated() {
            do {
                try await body(element)
            } catch {
                guard index > 0 else { throw error }
                return FileSystemError(error)
            }
        }
        return nil
    }

    /// Performs an undo record, and returns the record that redoes it. A step that fails
    /// ends it, with the steps before it in the record that redoes them.
    ///
    /// - Throws: when nothing could be undone.
    @discardableResult
    public func undo(_ record: UndoRecord) async throws -> OperationResult {
        switch record {
        case .none:
            return OperationResult(items: [], undo: .none)
        case .relocate(let relocations):
            return try await relocate(relocations)
        case .trash(let ids):
            return try await moveToTrash(ids) { try await trashEvenLocked($0) }
        case .restore(let trashed):
            var restored: [FileItem] = []
            let failure = try await each(trashed) { restored.append(try await restore($0)) }
            return OperationResult(
                items: restored, undo: .trash(restored.map(\.id)), failure: failure)
        case .archiveVersion(let version):
            guard let archives = self as? any ArchiveOperating else {
                throw FileSystemError.notWritable(version.archive)
            }
            return OperationResult(
                items: [], undo: .archiveVersion(try await archives.restore(version)))
        case .sequence(let records):
            return try await undo(inOrder: records)
        case .together(let records):
            var result = try await undo(inOrder: records)
            if let failure = result.failure {
                try await undo(result.undo)
                throw failure
            }
            if case .sequence(let redo) = result.undo { result.undo = .together(redo) }
            return result
        }
    }

    private func undo(inOrder records: [UndoRecord]) async throws -> OperationResult {
        var items: [FileItem] = []
        var redo: [UndoRecord] = []
        var failure: FileSystemError?
        for step in records where failure == nil {
            do {
                let result = try await undo(step)
                items += result.items
                redo.insert(result.undo, at: 0)
                failure = result.failure
            } catch {
                guard !redo.isEmpty else { throw error }
                failure = FileSystemError(error)
            }
        }
        return OperationResult(items: items, undo: .sequence(redo), failure: failure)
    }

    private func relocate(_ relocations: [Relocation]) async throws -> OperationResult {
        var moved: [FileItem] = []
        var back: [Relocation] = []
        let failure = try await each(relocations) { relocation in
            let item = try await item(at: relocation.item)
            guard let origin = item.parentID else { throw FileSystemError.notWritable(item.id) }
            let result = try await move(item, into: relocation.folder, as: relocation.name)
            moved.append(result)
            back.append(Relocation(item: result.id, folder: origin, name: item.name))
        }
        return OperationResult(items: moved, undo: .relocate(back), failure: failure)
    }
}
