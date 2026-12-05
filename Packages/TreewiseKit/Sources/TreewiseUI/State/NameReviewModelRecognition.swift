import Foundation
import TreewiseCore
import TreewiseModuleInterface

/// Recognizing the folder's pattern again with what its documents say (ADR 0168): the names
/// alone cannot tell that the part after a date is each document's sender, so an add-on
/// that reads contents is asked again with the values it found, once they are read.
extension NameReviewModel {
    /// The most files read for recognizing, beside the rows: enough to judge a pattern on,
    /// few enough that a folder of hundreds of documents is not all read for it.
    static let recognitionReads = 50

    /// Where the pattern may still be replaced by a better recognized one: not the user's
    /// own, a saved one or the user's default for selected files.
    private static let replaceableOrigins: Set<NameReviewModule.Origin> = [
        .derived, .moduleDefault, .notRecognized,
    ]

    /// Reads the documents the folder's names are learned from, for each add-on that reads
    /// contents and may work, and then recognizes its pattern again. The overview takes the
    /// new pattern while its pattern is still the recognized one and nothing is applied.
    /// Once per add-on and review, also for one turned on in the overview: rows read later
    /// do not ask again, so it settles.
    func recognizeWithContents() {
        let readers = modules.filter { module in
            module.isOn && !module.description.names.neededContent.isEmpty
                && !recognizedWithContents.contains(module.id) && mayWork(module.id)
                && Self.replaceableOrigins.contains(module.origin)
        }
        let files = Self.spread(
            folderItems.filter { !$0.isHidden && !$0.isContainer }, atMost: Self.recognitionReads)
        guard !readers.isEmpty, files.count >= PatternFit.minimumFits,
            dependencies.readsContents()
        else { return }
        recognizedWithContents.formUnion(readers.map(\.id))
        startReading()
        let (rows, before) = (reading, recognizing)
        recognizing = Task {
            // The rows' texts first, so a file a row reads is not read twice; not their
            // logos, which may take many seconds (ADR 0163).
            await rows?.value
            await before?.value
            for module in readers {
                await readForRecognizing(files, with: module)
                guard !Task.isCancelled else { break }
                if await recognizeAgain(module.id) { applyIfStillRecognized(module.id) }
            }
            finishReading()
        }
    }

    /// Keeps what an add-on found in a file's contents, to recognize with.
    func keepFound(_ values: [String: NameTemplate.Value], of item: FileItem, from moduleID: String)
    {
        foundInContents[moduleID, default: [:]][item.id] = values
    }

    /// Asks `id` again which templates the folder's names follow, with what the documents
    /// read so far gave, and keeps them as what it recognized; true when the best changed.
    /// The pattern in force is not touched.
    @discardableResult
    func recognizeAgain(_ id: String) async -> Bool {
        guard let module = modules.first(where: { $0.id == id }) else { return false }
        let files = folderItems.filter { !$0.isHidden && !$0.isContainer }
        let found = (foundInContents[id] ?? [:]).reduce(
            into: [String: [String: NameTemplate.Value]]()
        ) { byName, entry in
            guard !entry.value.isEmpty, let file = files.first(where: { $0.id == entry.key })
            else { return }
            byName[file.name] = entry.value
        }
        guard !found.isEmpty else { return false }
        let names = files.map(\.name)
        guard
            let templates = try? await dependencies.host.derivedTemplates(
                moduleID: id,
                in: NamesInFolder(
                    names: names, folderName: folder.name, years: years(for: module.description),
                    found: found),
                licence: licence),
            let best = templates.first,
            let index = modules.firstIndex(where: { $0.id == id })
        else { return false }
        let changed = best != modules[index].recognized
        modules[index].recognized = best
        modules[index].candidates = candidates(templates, for: module.description, names: names)
        return changed
    }

    /// Reads `files` with `module` for recognizing, as many at once as documents may be
    /// read (ADR 0073), from the cache where it can; a logo is not read for it, so a file
    /// whose text gives no sender has none here.
    private func readForRecognizing(_ files: [FileItem], with module: NameReviewModule) async {
        let unread = files.filter { foundInContents[module.id]?[$0.id] == nil }
        await withTaskGroup(of: Void.self) { group in
            var next = unread.makeIterator()
            func addNext() {
                guard !Task.isCancelled, let file = next.next() else { return }
                group.addTask { await self.readForRecognizing(file, with: module) }
            }
            for _ in 0..<Self.contentReadersAtOnce { addNext() }
            while await group.next() != nil { addNext() }
        }
    }

    private func readForRecognizing(_ file: FileItem, with module: NameReviewModule) async {
        if facts[file.id] == nil {
            facts[file.id] = await dependencies.makeRequest(
                file, folderItems.filter { !$0.isHidden })
        }
        guard let found = try? await contentValues(of: file, from: module) else { return }
        // A row may have read the file meanwhile, its logo too: that answer stays.
        if foundInContents[module.id]?[file.id] == nil {
            keepFound(found.values, of: file, from: module.id)
        }
    }

    /// Takes what `id` recognized as its pattern, while the pattern is still the recognized
    /// one and nothing is applied.
    private func applyIfStillRecognized(_ id: String) {
        guard outcome == nil, let index = modules.firstIndex(where: { $0.id == id }),
            Self.replaceableOrigins.contains(modules[index].origin)
        else { return }
        applyRecognized(to: &modules[index])
        replan()
    }

    /// At most `limit` of `items`, spread evenly over them, in their order.
    static func spread<Item>(_ items: [Item], atMost limit: Int) -> [Item] {
        guard items.count > limit, limit > 0 else { return items }
        return (0..<limit).map { items[$0 * items.count / limit] }
    }
}
