import Foundation
import TreewiseCore
import TreewiseModuleInterface

/// Smart Filing from a window: the name a file gets in the folder proposed, and moving it there
/// (ADR 0185).
extension BrowserState {
    /// The name `item` gets in `destination`, as a person reads it: the one Suggest Names
    /// proposes by the pattern of that folder, or the name it has where the folder shows no
    /// pattern, or the name would have a gap or hold personal data. A folder a template makes
    /// is asked as it will be once made, with the file in it (ADR 0189); one no template
    /// makes leaves the file its name.
    public func nameWhenFiled(
        _ item: FileItem, in destination: SmartFilingDestination, host: any AddOnHosting,
        store: any FolderSettingsStoring
    ) async -> String {
        let names = await nameWhenFiled([item], in: destination, host: host, store: store)
        return names[item.id] ?? ProposedName.shownName(fromDisk: item.name)
    }

    /// The names `items` get in `destination` when they are filed there together: those
    /// Suggest Names gives them together there, so a series goes on from file to file in the
    /// order of their names (ADR 0064, ADR 0188); else, each its own. Two files whose
    /// documents give one name both get it, and the review marks the later one.
    public func nameWhenFiled(
        _ items: [FileItem], in destination: SmartFilingDestination, host: any AddOnHosting,
        store: any FolderSettingsStoring
    ) async -> [FileItem.ID: String] {
        await namingWhenFiled(items, in: destination, host: host, store: store).names
            .mapValues(\.text)
    }

    /// The names of `nameWhenFiled`, with the folder's pattern and the parts of each name its
    /// fields filled in, for the review to show them as Suggest Names does (ADR 0188).
    public func namingWhenFiled(
        _ items: [FileItem], in destination: SmartFilingDestination, host: any AddOnHosting,
        store: any FolderSettingsStoring
    ) async -> SmartFilingNaming {
        let own = Dictionary(
            items.map { ($0.id, ProposedName.shownName(fromDisk: $0.name)) },
            uniquingKeysWith: { first, _ in first })
        guard !items.isEmpty,
            let review = await review(of: items, in: destination, host: host, store: store)
        else { return SmartFilingNaming(own) }
        await review.start()
        await review.waitUntilRead()
        var names = own.mapValues { SmartFilingNaming.Name($0) }
        for id in own.keys {
            guard let name = review.nameByPattern(of: id) else { continue }
            let marks = review.fieldMarks(of: id).map {
                SmartFilingNaming.Mark(
                    range: NSRange($0.range, in: name), colorIndex: $0.colorIndex)
            }
            names[id] = SmartFilingNaming.Name(name, marks: marks)
        }
        return SmartFilingNaming(
            pattern: review.patternWhenFiled, names: names,
            settingsToKeep: review.settingsToKeepWhenFiled,
            withoutPattern: review.withoutPatternWhenFiled)
    }

    /// A review of `items` in `destination`, as the folder is or as it will be when a template
    /// makes it, with the template's name settings and without writing any; nil where the
    /// folder is missing and no template makes it.
    private func review(
        of items: [FileItem], in destination: SmartFilingDestination, host: any AddOnHosting,
        store: any FolderSettingsStoring
    ) async -> NameReviewModel? {
        guard destination.isNew else {
            guard let folder = try? await fileSystem.item(at: destination.folder) else {
                return nil
            }
            return await makeNameReview(of: items, in: folder, host: host, store: store)
        }
        guard destination.isMadeByTemplate,
            let root = try? await fileSystem.item(at: destination.root)
        else { return nil }
        let catalog = Set(((try? await host.availableModules()) ?? []).map(\.id))
        let folder = FileItem(
            id: destination.folder,
            name: destination.path.last ?? root.name, kind: .folder,
            parentID: FileItem.ID(
                ([root.id.rawValue] + destination.path.dropLast()).joined(separator: "/")),
            volume: root.volume)
        return await makeNameReview(
            of: items, in: folder, isToBeMade: true, host: host,
            store: FolderSettingsToBeGiven(
                store: store, folder: destination.folder,
                given: destination.nameSettings?.folderSettings(catalog: catalog)))
    }

    /// Moves files to their folders under their names, as one step for Undo. What was filed
    /// before a failure stays filed, and Undo takes it back. A folder made for a move gets the
    /// name settings the move carries for it, with the add-ons of `catalog`, in `store`,
    /// unless it has its own (ADR 0101, ADR 0189).
    @discardableResult
    public func file(
        _ moves: [SmartFilingMove], resolver: any ConflictResolving, undoManager: UndoManager?,
        giving store: (any FolderSettingsStoring)? = nil, catalog: Set<String> = []
    ) async -> OperationResult? {
        let moves = moves.filter { $0.item.isMovable && !$0.item.id.isInsideArchive }
        guard !moves.isEmpty else { return nil }
        let control = TransferControl()
        var problem: FileSystemError?
        var made: [FileItem.ID: FolderNameSettings] = [:]
        let result = await runInTurn(control: control, progress: nil) {
            await self.perform(
                name: Self.actionName("File"), undoManager: undoManager,
                touching: Set(moves.compactMap(\.item.parentID))
            ) { operations in
                let outcome = await operations.file(
                    moves, resolver: resolver, progress: self.reporter(), control: control)
                if let failure = outcome.failure, outcome.result.changedNothing { throw failure }
                problem = outcome.failure
                made = outcome.made
                return outcome.result
            }
        }
        if let problem { failure = problem }
        if let store {
            await give(made, catalog: catalog, in: store)
            await keepRecognizedPatterns(of: moves, in: store)
        }
        guard let result else { return nil }
        clipboard = clipboard?.removing(Set(moves.map(\.item.id)))
        // A stopped run has fewer results, filed in the order they were given.
        await relocateFavorites(
            zip(moves, result.items).map { ($0.item.id, $1.id) })
        return result
    }
}

extension BrowserState {
    /// Gives each folder in `made` its name settings, unless it has its own.
    fileprivate func give(
        _ made: [FileItem.ID: FolderNameSettings], catalog: Set<String>,
        in store: any FolderSettingsStoring
    ) async {
        for (folder, names) in made {
            guard let given = names.folderSettings(catalog: catalog),
                await store.settings(forFolderAt: folder.rawValue) == nil
            else { continue }
            await store.save(given, forFolderAt: folder.rawValue)
        }
    }
}

extension BrowserState {
    /// Makes the pattern recognized in each folder a file was filed to by it the folder's
    /// own, unless the folder has one there (ADR 0195).
    fileprivate func keepRecognizedPatterns(
        of moves: [SmartFilingMove], in store: any FolderSettingsStoring
    ) async {
        var kept: Set<FileItem.ID> = []
        for move in moves {
            guard let settings = move.settingsToKeep else { continue }
            let folder = FileItem.ID(([move.root.rawValue] + move.path).joined(separator: "/"))
            guard kept.insert(folder).inserted else { continue }
            var toSave = await store.settings(forFolderAt: folder.rawValue) ?? settings
            for (module, pattern) in settings.templates where toSave.templates[module] == nil {
                toSave.templates[module] = pattern
            }
            await store.save(toSave, forFolderAt: folder.rawValue)
        }
    }
}

extension OperationResult {
    /// Whether there is nothing to undo.
    fileprivate var changedNothing: Bool { items.isEmpty && undo == .sequence([]) }
}

extension NameReviewModel {
    /// The pattern a file filed here is named by, as the user wrote it: that of the first
    /// add-on on with a pattern of the folder's own; nil where the folder shows none.
    var patternWhenFiled: String? {
        modules.first { $0.isOn && $0.origin != .usersDefault && $0.template != nil }?
            .templateText
    }

    /// Why the folder has no pattern to name a file filed here by; nil where it has one.
    var withoutPatternWhenFiled: String? {
        guard patternWhenFiled == nil, let module = modules.first(where: \.isOn) else {
            return nil
        }
        return NameReviewText.withoutPattern(module)
    }

    /// The folder's settings with each pattern recognized in it, which filing by it keeps
    /// (ADR 0195); nil where none is recognized.
    var settingsToKeepWhenFiled: FolderSettings? {
        let recognized = modules.filter { $0.isOn && $0.origin == .derived && $0.template != nil }
        guard !recognized.isEmpty else { return nil }
        var kept = settings
        for module in recognized { kept.templates[module.id] = module.templateText }
        return kept
    }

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
