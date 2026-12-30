/// One file to file: the folder it goes to, below one that is there, and its name there
/// (ADR 0185).
public struct SmartFilingMove: Hashable, Sendable {
    /// The file.
    public let item: FileItem
    /// The folder the user pointed at.
    public let root: FileItem.ID
    /// The folders from there down to where the file goes; those that are missing are made.
    public let path: [String]
    /// The name the file gets.
    public let name: String
    /// The name settings a template gives the folder at `path`, for when filing makes it
    /// (ADR 0189).
    public let nameSettings: FolderNameSettings?

    /// Creates it.
    public init(
        item: FileItem, root: FileItem.ID, path: [String], name: String,
        nameSettings: FolderNameSettings? = nil
    ) {
        self.item = item
        self.root = root
        self.path = path
        self.name = name
        self.nameSettings = nameSettings
    }
}

/// What filing did.
public struct SmartFilingOutcome: Sendable {
    /// The files where they are now, and how to take all of it back.
    public let result: OperationResult
    /// Why a file could not be filed, which ended the run; those before it stay filed.
    public let failure: FileSystemError?
    /// The folders filing made that a template gives name settings, with those settings.
    public var made: [FileItem.ID: FolderNameSettings] = [:]
}

extension FileOperating {
    /// Moves each file to its folder under its name, makes the folders that are missing, and
    /// gives one record that undoes it all: the files go back, and the folders made go.
    public func file(
        _ moves: [SmartFilingMove], resolver: any ConflictResolving,
        progress: @escaping @Sendable (OperationProgress) -> Void = { _ in },
        control: TransferControl = TransferControl()
    ) async -> SmartFilingOutcome {
        var runner = SmartFilingRunner(
            operations: self, resolver: resolver, progress: progress, control: control)
        return await runner.run(moves)
    }
}

/// Files files one by one, settling name conflicts with a resolver, as `TransferRunner` does
/// for a transfer to one folder.
private struct SmartFilingRunner {
    let operations: any FileOperating
    let resolver: any ConflictResolving
    let progress: @Sendable (OperationProgress) -> Void
    let control: TransferControl

    private var filed: [FileItem] = []
    private var undo: [UndoRecord] = []
    private var made: [FileItem.ID: FolderNameSettings] = [:]
    /// The bytes of the files copied so far, and of all to copy.
    private var bytes: (done: Int64, total: Int64) = (0, 0)

    init(
        operations: any FileOperating, resolver: any ConflictResolving,
        progress: @escaping @Sendable (OperationProgress) -> Void, control: TransferControl
    ) {
        self.operations = operations
        self.resolver = resolver
        self.progress = progress
        self.control = control
    }

    mutating func run(_ moves: [SmartFilingMove]) async -> SmartFilingOutcome {
        let sizes = await bytesToCopy(moves)
        bytes.total = sizes.reduce(0, +)
        progress(OperationProgress(completedBytes: 0, totalBytes: bytes.total))
        for (move, size) in zip(moves, sizes) {
            guard !Task.isCancelled, await control.untilResumed() else {
                return outcome(stopped: true)
            }
            do {
                guard try await file(move) else { return outcome(stopped: true) }
                bytes.done += size
                progress(OperationProgress(completedBytes: bytes.done, totalBytes: bytes.total))
            } catch FileSystemError.cancelled {
                return outcome(stopped: true)
            } catch {
                return outcome(failure: FileSystemError(error))
            }
        }
        return outcome()
    }

    /// The bytes each file will copy: none within a volume, where a move is a rename. One that
    /// cannot be read counts none, and says why at its turn.
    private func bytesToCopy(_ moves: [SmartFilingMove]) async -> [Int64] {
        var sizes: [Int64] = []
        for move in moves {
            let volume = try? await operations.item(at: move.root).volume
            let copies = volume != nil && volume != move.item.volume
            sizes.append(copies ? (try? await operations.byteCount(of: move.item)) ?? 0 : 0)
        }
        return sizes
    }

    /// Files one file; false when the user stopped at its name.
    private mutating func file(_ move: SmartFilingMove) async throws -> Bool {
        guard FileName.isValid(move.name) else { throw FileSystemError.invalidName(move.name) }
        guard let origin = move.item.parentID else {
            throw FileSystemError.notWritable(move.item.id)
        }
        // A file that is gone makes no folder.
        let item = try await operations.item(at: move.item.id)
        let (folder, isMade) = try await folder(at: move.path, below: move.root)
        if isMade, let settings = move.nameSettings { made[folder] = settings }
        guard let place = try await place(for: move, item, in: folder) else { return false }
        let landed: FileItem
        do {
            landed = try await operations.move(
                item, into: folder, as: place.name, onFile: report, control: control)
        } catch {
            // The file replaced is back when the one in its place does not arrive; one that
            // cannot come back now stays in the undo record.
            if let replaced = place.replaced,
                (try? await operations.restore(replaced)) == nil
            {
                undo.append(.restore([replaced]))
            }
            throw error
        }
        if let replaced = place.replaced { undo.append(.restore([replaced])) }
        filed.append(landed)
        undo.append(
            .relocate([Relocation(item: landed.id, folder: origin, name: item.name)]))
        return true
    }

    /// The folder at `path`, made where it is missing, and whether it was made.
    private mutating func folder(at path: [String], below root: FileItem.ID) async throws
        -> (FileItem.ID, isMade: Bool)
    {
        var folder = root
        var isNew = false
        for name in path {
            let key = ConflictResolver.comparisonKey(name)
            let there =
                isNew
                ? nil
                : try await operations.itemsByName(in: folder).values.first {
                    ConflictResolver.comparisonKey($0.name) == key
                }
            if let there {
                guard there.acceptsItems else { throw FileSystemError.notWritable(there.id) }
                folder = there.id
            } else {
                let made = try await operations.createFolder(in: folder, named: name)
                // Undo takes the topmost away, with the folders in it.
                if !isNew { undo.append(.trash([made.id])) }
                isNew = true
                folder = made.id
            }
        }
        return (folder, isNew)
    }

    /// The name `item` gets in `folder`, and the file in the Trash that had it; nil when the
    /// user stopped.
    private func place(
        for move: SmartFilingMove, _ item: FileItem, in folder: FileItem.ID
    ) async throws -> (name: String, replaced: TrashedItem?)? {
        let key = ConflictResolver.comparisonKey(move.name)
        let there = try await operations.itemsByName(in: folder).values
        guard
            let taken = there.first(where: {
                $0.id != item.id && ConflictResolver.comparisonKey($0.name) == key
            })
        else { return (move.name, nil) }
        var incoming = item
        incoming.name = move.name
        switch await resolver.decide(existing: taken, incoming: incoming) {
        case .stop:
            return nil
        case .keepBoth:
            let name = ConflictResolver.availableName(
                for: move.name, kind: item.kind, among: there.map(\.name))
            return (name, nil)
        case .replace:
            return (move.name, try await operations.trash(taken.id))
        }
    }

    /// Passes on a copy to another volume, on top of the files before it; a move within one
    /// takes no time to show.
    private var report: FileCopyProgress {
        let (progress, bytes) = (progress, bytes)
        return { file, copied in
            progress(
                OperationProgress(
                    completedBytes: bytes.done + copied, totalBytes: bytes.total,
                    currentName: file))
        }
    }

    private func outcome(stopped: Bool = false, failure: FileSystemError? = nil)
        -> SmartFilingOutcome
    {
        SmartFilingOutcome(
            result: OperationResult(
                items: filed, undo: .sequence(undo.reversed()), stopped: stopped),
            failure: failure, made: made)
    }
}
