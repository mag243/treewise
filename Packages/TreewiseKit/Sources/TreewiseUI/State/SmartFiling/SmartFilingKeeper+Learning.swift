import Foundation
import TreewiseCore
import TreewiseFileSystem
import TreewiseModuleInterface

/// The folders Treewise learns from (ADR 0186, ADR 0187, ADR 0189).
extension SmartFilingKeeper {
    /// What a folder about to be pointed at holds, for the sheet with its folders.
    ///
    /// - Throws: when the folder cannot be read.
    public func tree(of folder: FileItem.ID) async throws -> SmartFilingTree {
        guard let trees else { throw SmartFilingProblem.mayNotWork }
        return try await trees.tree(below: folder)
    }

    /// What was below a folder Treewise learns from when it last looked; nil for another
    /// folder, or before it looked.
    public func knownTree(of folder: FileItem.ID) -> SmartFilingTree? {
        learned.first { $0.folder.path == folder.rawValue }?.tree
    }

    /// The choice a folder pointed at starts with.
    public var newSource: SmartFilingSource { SmartFilingSource(device: dependencies.deviceName) }

    /// Has Treewise learn from a folder, or changes what of it is read. Pointing at it is the
    /// user's leave to read it (ADR 0187).
    public func learn(from folder: FileItem.ID, _ source: SmartFilingSource) async {
        await dependencies.folders.setSmartFiling(source, forFolderAt: folder.rawValue)
        await loadFolders()
        if let id = learned.first(where: { $0.folder.path == folder.rawValue })?.id {
            readAgain(id)
        }
    }

    /// Stops learning from a folder and removes all that was kept of it, at once (ADR 0187).
    public func forget(_ id: String) async {
        guard let folder = learned.first(where: { $0.id == id })?.folder else { return }
        await dependencies.folders.setSmartFiling(nil, forFolderAt: folder.path)
        await loadFolders()
        readWhatDidNotFit()
        look()
    }

    /// Chooses how much may be kept of all folders on this Mac (ADR 0192). Nothing kept goes
    /// for a lower limit; with a higher one, the folders that did not fit are read.
    public func setLimit(_ bytes: Int) async {
        await dependencies.store.setLimit(bytes)
        limit = bytes
        readWhatDidNotFit()
    }

    /// Reads again the folders that passed the limit, as there may be room now.
    private func readWhatDidNotFit() {
        for index in learned.indices where learned[index].status == .failed(.tooMuch) {
            learned[index].status = .waiting
            enqueue(learned[index].id)
        }
        startLearning()
    }

    /// Reads a folder when its turn comes.
    public func readAgain(_ id: String) {
        guard learned.contains(where: { $0.id == id }) else { return }
        enqueue(id)
        startLearning()
    }

    /// Brings the list in line with the folders' settings: what is kept of a folder that is
    /// off the list goes, one that moved is found, and one that is new is read.
    func loadFolders() async {
        guard let addOn, let capabilities = addOn.smartFiling else { return }
        let writer = SmartFilingAddOn(id: addOn.id, version: capabilities.version)
        await findMovedFolders(writer)
        let folders = await dependencies.folders.foldersForSmartFiling()
        await dependencies.store.removeAll(except: Set(folders.map(\.id)))
        var kept: [String: SmartFilingKnowledge] = [:]
        for folder in folders where !learned.contains(where: { $0.id == folder.id }) {
            kept[folder.id] = await dependencies.store.knowledge(ofFolder: folder.id, by: writer)
        }
        var sizes: [String: Int] = [:]
        for folder in folders {
            sizes[folder.id] = await dependencies.store.kept(ofFolder: folder.id)
        }
        let limit = await dependencies.store.limit
        // From here on nothing waits, so nothing read meanwhile is put back.
        guard self.addOn == addOn else { return }
        self.limit = limit
        learned = folders.map { folder in
            guard var known = learned.first(where: { $0.id == folder.id }) else {
                var new = Learned(folder: folder)
                new.knowledge = kept[folder.id]
                new.kept = sizes[folder.id] ?? 0
                enqueue(folder.id)
                return new
            }
            known.kept = sizes[folder.id] ?? 0
            // One past the limit is read again when there is room, not at every look.
            if case .failed(let problem) = known.status, problem != .tooMuch {
                // Its drive may be back, where nothing could be followed before.
                following.removeValue(forKey: SmartFilingFolderKey(known.folder))?.cancel()
                known.status = .waiting
                enqueue(folder.id)
            }
            if known.folder != folder { enqueue(folder.id) }
            known.folder = folder
            return known
        }
        queue.removeAll { id in !learned.contains { $0.id == id } }
        scopes = scopes.filter { id, _ in learned.contains { $0.id == id } }
        // One taken off the list is read no further; `learn(_:)` removes what was kept.
        if let folderRead, !learned.contains(where: { $0.id == folderRead }) { reading?.cancel() }
        follow()
        startLearning()
    }

    private func enqueue(_ id: String) {
        if !queue.contains(id) { queue.append(id) }
    }

    /// Finds folders that were renamed or moved while Treewise did not look: the bookmark
    /// says where, and the id on the folder there that it is the same one (ADR 0189).
    private func findMovedFolders(_ writer: SmartFilingAddOn) async {
        for folder in await dependencies.folders.foldersForSmartFiling()
        where FolderSettingsStore.id(onFolderAt: folder.path) != folder.id {
            guard
                let bookmark = await dependencies.store.knowledge(
                    ofFolder: folder.id, by: writer)?.bookmark,
                let path = try? SystemBookmarkResolver().resolve(bookmark).url.path,
                path != folder.path, FolderSettingsStore.id(onFolderAt: path) == folder.id
            else { continue }
            // Asking for its settings there records its new place.
            _ = await dependencies.folders.settings(forFolderAt: path)
        }
    }

    /// Reads the folders that wait, one after another.
    private func startLearning() {
        guard learning == nil, !queue.isEmpty else { return }
        // Learning waits on no one, so it gives way to what the user does (ADR 0189).
        learning = Task(priority: .utility) { [weak self] in
            while let self, !Task.isCancelled, !queue.isEmpty {
                await learn(queue.removeFirst())
            }
            guard let self, !Task.isCancelled else { return }
            learning = nil
            look()
            askAgain()
        }
    }

    private func learn(_ id: String) async {
        guard let reader, let trees, let folder = learned.first(where: { $0.id == id })?.folder
        else { return }
        let learner = SmartFilingLearner(
            reader: reader, store: dependencies.store, trees: trees,
            fileSystem: dependencies.fileSystem)
        folderRead = id
        defer { (folderRead, reading) = (nil, nil) }
        let licence = dependencies.licence()
        let progress: @Sendable (Int, Int) -> Void = { [weak self] done, total in
            Task { @MainActor in self?.note(.reading(done: done, of: total), for: id) }
        }
        // Known before the documents are read, which can take long.
        let found: @Sendable (SmartFilingTree) -> Void = { [weak self] tree in
            Task { @MainActor in self?.note(tree, for: id) }
        }
        let reading = Task {
            try await learner.learn(folder, licence: licence, found: found, progress: progress)
        }
        self.reading = reading
        let result = await withTaskCancellationHandler {
            await reading.result
        } onCancel: {
            reading.cancel()
        }
        // Smart Filing was turned off meanwhile; what was learned stays for when it is on.
        guard !Task.isCancelled else { return }
        guard learned.contains(where: { $0.id == id }) else {
            // It was taken off the list while it was read, which leaves nothing of it.
            return await dependencies.store.remove(folder: id)
        }
        switch result {
        case .success(let (knowledge, tree)): await take(knowledge, tree, of: folder)
        case .failure(let problem as SmartFilingProblem): await note(problem, for: id)
        case .failure: break
        }
    }

    /// Takes what was learned of a folder.
    private func take(
        _ knowledge: SmartFilingKnowledge, _ tree: SmartFilingTree, of folder: SmartFilingFolder
    ) async {
        let id = folder.id
        // Finding the months of a large tree takes long, so it is done away from the screen.
        let scope = await Task.detached {
            SmartFilingScope(
                knowledge.followedSource ?? folder.source, folders: tree.folders)
        }.value
        await keep(knowledge.followedSource, of: folder)
        let kept = await dependencies.store.kept(ofFolder: id)
        // Found after the last wait: the folder may be off the list by then.
        guard let index = learned.firstIndex(where: { $0.id == id }) else { return }
        scopes[id] = scope
        learned[index].knowledge = knowledge
        learned[index].tree = tree
        learned[index].status = .ready
        learned[index].kept = kept
        await leaveOutCopies(in: knowledge, of: learned[index].folder)
    }

    private func note(_ tree: SmartFilingTree, for id: String) {
        guard let index = learned.firstIndex(where: { $0.id == id }) else { return }
        learned[index].tree = tree
    }

    private func note(_ problem: SmartFilingProblem, for id: String) async {
        guard let index = learned.firstIndex(where: { $0.id == id }) else { return }
        learned[index].status = .failed(problem)
        guard problem == .tooMuch else { return }
        // A folder kept before keeps what it had; a new one has nothing kept.
        let kept = await dependencies.store.kept(ofFolder: id)
        guard let index = learned.firstIndex(where: { $0.id == id }) else { return }
        learned[index].kept = kept
        if kept == 0 { learned[index].knowledge = nil }
    }

    /// Keeps the user's choice with a folder left out written by its new name, so it follows
    /// on every Mac (ADR 0189).
    private func keep(_ followed: SmartFilingSource?, of folder: SmartFilingFolder) async {
        guard let followed else { return }
        await dependencies.folders.setSmartFiling(followed, forFolderAt: folder.path)
        await loadFolders()
    }

    /// A folder of copies is left out until the user ticks it (ADR 0186); the folder is then
    /// read again without it, which forgets its documents.
    private func leaveOutCopies(in knowledge: SmartFilingKnowledge, of folder: SmartFilingFolder)
        async
    {
        guard let copies = knowledge.report?.copies, !copies.isEmpty else { return }
        var source = folder.source
        source.found(copies: copies)
        guard source != folder.source else { return }
        await dependencies.folders.setSmartFiling(source, forFolderAt: folder.path)
        await loadFolders()
    }

    /// Notes how far reading a folder is, unless that ended: progress may arrive after.
    private func note(_ status: Learned.Status, for id: String) {
        guard folderRead == id, let index = learned.firstIndex(where: { $0.id == id }) else {
            return
        }
        learned[index].status = status
    }

    /// Hears changes below the folders learned from, by Treewise or anything else, and reads a
    /// folder again once it is quiet there.
    private func follow() {
        let keys = Set(learned.map { SmartFilingFolderKey($0.folder) })
        for (key, task) in following where !keys.contains(key) {
            task.cancel()
            following[key] = nil
        }
        for key in keys where following[key] == nil {
            following[key] = whenQuiet(
                below: key.path, each: { [weak self] in self?.checkPlaces() },
                then: { [weak self] in self?.readAgain(key.id) })
        }
    }

    /// Calls `each` at every change below `path`, and `act` once nothing changed there for
    /// the quiet time; `ended` once `path` cannot be followed any more, unless it was cancelled.
    func whenQuiet(
        below path: String, each: @escaping @MainActor () -> Void = {},
        then act: @escaping @MainActor () -> Void,
        ended: @escaping @MainActor () -> Void = {}
    ) -> Task<Void, Never> {
        let changes = dependencies.changes.changes(below: FileItem.ID(path))
        let quietTime = dependencies.quietTime
        return Task {
            var waiting: Task<Void, Never>?
            for await _ in changes {
                each()
                waiting?.cancel()
                waiting = Task {
                    do {
                        try await Task.sleep(for: quietTime)
                        act()
                    } catch {
                        return
                    }
                }
            }
            waiting?.cancel()
            if !Task.isCancelled { ended() }
        }
    }
}
