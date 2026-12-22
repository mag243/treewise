import Foundation
import TreewiseCore
import TreewiseFileSystem
import TreewiseModuleInterface

/// The proposals: unasked in the watched folders, and for any file the user asks about
/// (ADR 0185, ADR 0186).
extension SmartFilingKeeper {
    /// Whether the user can ask where these items belong: files, while filing works.
    public func canAsk(about items: [FileItem]) -> Bool {
        isWorking && !items.isEmpty
            && items.allSatisfy {
                $0.kind == .file && $0.isMovable && !$0.id.isInsideArchive
            }
    }

    /// Where `item` belongs, as the user asked: at any sureness, and with no folder where
    /// Treewise does not know.
    ///
    /// - Throws: `SmartFilingProblem` when the add-on may not work or cannot be reached.
    public func proposal(for item: FileItem) async throws -> SmartFilingProposal {
        let answer: SmartFilingProposal
        if let ready = proposals[item.id], ready.item == item {
            answer = ready
        } else {
            do {
                answer = try await advice(for: item)
            } catch is NameModuleHostError {
                throw SmartFilingProblem.unreachable
            }
        }
        // A bound, not an order: those asked about are the few files selected now.
        if answers.count >= Self.answersKept { answers.removeAll() }
        answers[item.id] = answer
        return answer
    }

    /// Where `item` belongs.
    ///
    /// - Throws: `SmartFilingProblem` where no file can be asked about, `NameModuleHostError`
    ///   where the add-on failed on this one, and `CancellationError`.
    func advice(for item: FileItem) async throws -> SmartFilingProposal {
        guard let reader, let addOn else { throw SmartFilingProblem.mayNotWork }
        let nothing = SmartFilingProposal.unknown(item)
        let licence = dependencies.licence()
        let record = try await record(of: item, by: reader, licence: licence)
        guard record.saysSomething else { return nothing }
        let usable = learned.compactMap { learned -> (SmartFilingFolder, SmartFilingMemory)? in
            guard let knowledge = learned.knowledge, knowledge.isComplete else { return nil }
            return knowledge.memory.map { (learned.folder, $0) }
        }
        guard !usable.isEmpty else { return nothing }
        let question = SmartFilingQuestion(
            name: (item.name as NSString).deletingPathExtension, record: record,
            learned: usable.map { folder, memory in
                .init(
                    id: folder.id, folderName: (folder.path as NSString).lastPathComponent,
                    memory: memory)
            }, created: item.created, licence: licence)
        let advice: SmartFilingAdvice?
        do {
            advice = try await dependencies.host.smartFilingAdvice(
                moduleID: addOn.id, question: question)
        } catch NameModuleHostError.unavailable {
            throw SmartFilingProblem.unreachable
        }
        guard let advice else { throw SmartFilingProblem.mayNotWork }
        return await SmartFilingDestinations(
            fileSystem: dependencies.fileSystem,
            roots: Dictionary(
                usable.map { ($0.0.id, FileItem.ID($0.0.path)) },
                uniquingKeysWith: { first, _ in first }),
            templates: await dependencies.templates.templates()
        ).proposal(for: item, by: advice)
    }

    private func record(of item: FileItem, by reader: SmartFilingReader, licence: LicenceContext)
        async throws -> SmartFilingRecord
    {
        guard let file = SmartFilingTreeReader.file(item, in: []) else {
            return try await reader.record(of: item, licence: licence)
        }
        if let known = records[file.key], known.size == file.size,
            known.modified == file.modified
        {
            return known.record
        }
        let record = try await reader.record(of: item, licence: licence)
        records[file.key] = KnownRecord(
            size: file.size, modified: file.modified, record: record)
        return record
    }

    // MARK: - Watched folders

    /// Watches a folder, or changes how it is watched.
    public func watch(_ folder: WatchedFolder) async {
        await dependencies.watched.keep(folder)
        await reloadWatched()
    }

    /// A folder to watch from now on.
    public func newWatchedFolder(at folder: FileItem.ID) -> WatchedFolder {
        WatchedFolder(path: folder.rawValue, since: dependencies.now())
    }

    /// How many files already in a folder Treewise would propose for, for the sheet to watch it.
    public func documentsThere(in folder: FileItem.ID) async -> Int {
        let items = (try? await dependencies.fileSystem.contents(of: folder)) ?? []
        return items.count {
            !$0.isHidden && $0.kind == .file && trees?.reads($0.name) == true
        }
    }

    /// Stops watching a folder.
    public func stopWatching(_ id: UUID) async {
        await dependencies.watched.remove(id)
        await reloadWatched()
    }

    /// Makes no proposal for a file any more, in its watched folder (ADR 0186).
    public func dismiss(_ item: FileItem) async {
        proposals[item.id] = nil
        guard let parent = item.parentID?.rawValue,
            var folder = watched.first(where: { $0.path == parent }),
            let key = SmartFilingTreeReader.file(item, in: [])?.key
        else { return }
        folder.dismissed.insert(key)
        await dependencies.watched.keep(folder)
        watched = await dependencies.watched.all()
        // A look that ended meanwhile did not know of it yet.
        proposals[item.id] = nil
    }

    /// How many proposals are ready in a folder, for the sidebar.
    public func readyCount(in folder: FileItem.ID) -> Int {
        proposals.values.count { $0.item.parentID == folder }
    }

    /// How many proposals are ready in each folder that has any.
    public var readyCounts: [FileItem.ID: Int] {
        Dictionary(grouping: proposals.values.compactMap(\.item.parentID)) { $0 }
            .mapValues(\.count)
    }

    /// Watches the folders kept to watch, and looks in them.
    func reloadWatched() async {
        watched = await dependencies.watched.all()
        startWatching()
        look()
    }

    func startWatching() {
        let paths = Set(watched.map(\.path))
        for (path, task) in watching where !paths.contains(path) {
            task.cancel()
            watching[path] = nil
        }
        for path in paths where watching[path] == nil {
            // A folder that is not there cannot be followed; it is tried again at a refresh, as
            // when a drive came back.
            watching[path] = whenQuiet(
                below: path, then: { [weak self] in self?.look() },
                ended: { [weak self] in self?.watching[path] = nil })
        }
    }

    /// Looks at the files in the watched folders again, after something changed there or in
    /// what Treewise knows.
    func look() {
        guard isWorking else { return }
        guard looking == nil else {
            looksAgain = true
            return
        }
        // A file that comes in is one the user waits for.
        looking = Task(priority: .userInitiated) { [weak self] in
            repeat {
                self?.looksAgain = false
                await self?.lookOnce()
            } while !Task.isCancelled && self?.looksAgain == true
            if !Task.isCancelled { self?.looking = nil }
        }
    }

    private func lookOnce() async {
        var found: [FileItem.ID: SmartFilingProposal] = [:]
        var seen: Set<SmartFilingFile.Key> = []
        for folder in watched {
            let items =
                (try? await dependencies.fileSystem.contents(of: FileItem.ID(folder.path))) ?? []
            for item in items where !item.isHidden && !item.isOnlyOnline && item.kind == .file {
                guard !Task.isCancelled else { return }
                guard trees?.reads(item.name) == true,
                    let key = SmartFilingTreeReader.file(item, in: [])?.key,
                    folder.watches(key, added: item.added)
                else { continue }
                seen.insert(key)
                do {
                    let proposal = try await advice(for: item)
                    if Self.isReady(proposal, in: folder) { found[item.id] = proposal }
                } catch is NameModuleHostError {
                    // This file alone; what was known of it stays.
                    if let known = proposals[item.id], known.item == item { found[item.id] = known }
                } catch {
                    return
                }
            }
        }
        guard !Task.isCancelled else { return }
        proposals = found.filter { isStillWatched($0.value.item) }
        records = records.filter { seen.contains($0.key) }
    }

    /// Whether a file is still one to propose for: a look takes a while, and the user may have
    /// dismissed it meanwhile.
    private func isStillWatched(_ item: FileItem) -> Bool {
        guard let key = SmartFilingTreeReader.file(item, in: [])?.key else { return false }
        return watched.contains {
            $0.path == item.parentID?.rawValue && $0.watches(key, added: item.added)
        }
    }

    /// Whether a proposal is made unasked: for a file that is not where it belongs already,
    /// when Treewise is as sure as the folder asks.
    private static func isReady(_ proposal: SmartFilingProposal, in folder: WatchedFolder) -> Bool {
        guard !proposal.isInPlace else { return false }
        return switch proposal.sureness {
        case .ofOne: true
        case .ofOneOfThree: folder.proposesOneOfThree
        case .ofNone: false
        }
    }
}
