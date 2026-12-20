import Foundation
import TreewiseCore
import TreewiseModuleInterface

/// Smart Filing from a window: the name a file gets in the folder proposed, and moving it there
/// (ADR 0185).
extension BrowserState {
    /// The name `item` gets in `destination`, as a person reads it: the one Suggest Names
    /// proposes by the pattern of that folder, or the name it has where the folder shows no
    /// pattern, the name would have a gap or hold personal data, or is not there yet.
    public func nameWhenFiled(
        _ item: FileItem, in destination: SmartFilingDestination, host: any AddOnHosting,
        store: any FolderSettingsStoring
    ) async -> String {
        let own = ProposedName.shownName(fromDisk: item.name)
        guard !destination.isNew,
            let folder = try? await fileSystem.item(at: destination.folder),
            let review = await makeNameReview(of: [item], in: folder, host: host, store: store)
        else { return own }
        await review.start()
        await review.waitUntilRead()
        return review.nameByPattern(of: item.id) ?? own
    }

    /// Moves files to their folders under their names, as one step for Undo. What was filed
    /// before a failure stays filed, and Undo takes it back.
    @discardableResult
    public func file(
        _ moves: [SmartFilingMove], resolver: any ConflictResolving, undoManager: UndoManager?
    ) async -> OperationResult? {
        let moves = moves.filter { $0.item.isMovable && !$0.item.id.isInsideArchive }
        guard !moves.isEmpty else { return nil }
        let control = TransferControl()
        var problem: FileSystemError?
        let result = await runInTurn(control: control, progress: nil) {
            await self.perform(
                name: Self.actionName("File"), undoManager: undoManager,
                touching: Set(moves.compactMap(\.item.parentID))
            ) { operations in
                let outcome = await operations.file(
                    moves, resolver: resolver, progress: self.reporter(), control: control)
                if let failure = outcome.failure, outcome.result.changedNothing { throw failure }
                problem = outcome.failure
                return outcome.result
            }
        }
        if let problem { failure = problem }
        guard let result else { return nil }
        clipboard = clipboard?.removing(Set(moves.map(\.item.id)))
        // A stopped run has fewer results, filed in the order they were given.
        await relocateFavorites(
            zip(moves, result.items).map { ($0.item.id, $1.id) })
        return result
    }
}

extension OperationResult {
    /// Whether there is nothing to undo.
    fileprivate var changedNothing: Bool { items.isEmpty && undo == .sequence([]) }
}

extension NameReviewModel {
    /// The name proposed for a file by the pattern of its folder, when it can be used as it
    /// is; nil where the folder shows no pattern or the file's own name already fits it.
    func nameByPattern(of id: FileItem.ID) -> String? {
        guard let entry = session?.entries.first(where: { $0.id == id }),
            let proposal = entry.currentProposal, proposal.gaps.isEmpty, entry.problem == nil,
            entry.personalData.isEmpty,
            proposal.moduleIDs.contains(where: { id in
                modules.contains { $0.id == id && $0.origin != .usersDefault }
            })
        else { return nil }
        return proposal.name
    }
}
