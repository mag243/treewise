import Foundation
import TreewiseCore
import TreewiseModuleInterface

/// Recognizing the folder's pattern again with what its documents say (ADR 0168): the names
/// alone cannot tell that the part after a date is each document's sender, so an add-on
/// that reads contents is asked again with the values it found, once they are read.
extension NameReviewModel {
    /// How many documents are read before the pattern is recognized with them a first time,
    /// and at a time after that: enough to judge a pattern on, so a folder of hundreds of
    /// documents gets its pattern before all are read.
    static let recognitionReads = 50

    /// Where the pattern may still be replaced by a better recognized one: not the user's
    /// own, a saved one or the user's default for selected files.
    private static let replaceableOrigins: Set<NameReviewModule.Origin> = [
        .derived, .moduleDefault, .notRecognized,
    ]

    /// Whether a better recognized pattern may take the place of the one in `module`; not
    /// while the user is typing one that cannot be used yet.
    static func isReplaceable(_ module: NameReviewModule) -> Bool {
        module.templateProblem == nil && replaceableOrigins.contains(module.origin)
    }

    /// Reads the folder's documents for each add-on that reads contents and may work: the
    /// senders they give say how each sender is spelled, whatever the pattern (ADR 0171),
    /// and a pattern that is still the recognized one is recognized again with them. The
    /// first `recognitionReads` documents, spread over the folder, give a first answer; the
    /// rest follow, and then the logos. Once per add-on and review, also for one turned on
    /// in the overview: rows read later do not ask again, so it settles.
    func recognizeWithContents() {
        let readers = modules.filter { module in
            module.isOn && !module.description.names.neededContent.isEmpty
                && !recognizedWithContents.contains(module.id) && mayWork(module.id)
        }
        let files = folderItems.filter { !$0.isHidden && !$0.isContainer }
        guard !readers.isEmpty, !files.isEmpty, dependencies.readsContents() else { return }
        recognizedWithContents.formUnion(readers.map(\.id))
        startReading()
        examplesAreUnread = isByExample
        let (rows, before) = (reading, recognizing)
        recognizing = Task {
            await before?.value
            // The examples before the rows, which in a large folder take long.
            let goesOn = await readExamples(with: readers)
            examplesAreUnread = false
            // The rows' texts first, so a file a row reads is not read twice; not their
            // logos yet, which may take many seconds (ADR 0163).
            await rows?.value
            for module in readers where goesOn {
                guard await readEveryDocument(files, with: module) else { break }
            }
            finishReading()
        }
    }

    /// Reads the documents of the files selected as examples, and their logos, with each of
    /// `readers`, and recognizes in the examples again with them, so their pattern does not
    /// wait for the folder's other documents (ADR 0175); false when it was cancelled.
    private func readExamples(with readers: [NameReviewModule]) async -> Bool {
        guard isByExample else { return true }
        for module in readers {
            let logos = await readForRecognizing(examples, with: module)
            guard !Task.isCancelled else { return false }
            await readLogosForRecognizing(logos)
            guard !Task.isCancelled else { return false }
            await recognizeInExamplesAgain(module.id)
        }
        return true
    }

    /// Reads `files` with `module`, the first part and then the rest part by part, then
    /// their logos, and takes what each part gave; false when it was cancelled.
    private func readEveryDocument(_ files: [FileItem], with module: NameReviewModule) async
        -> Bool
    {
        let first = Self.spread(files, atMost: Self.recognitionReads)
        let firstIDs = Set(first.map(\.id))
        let rest = files.filter { !firstIDs.contains($0.id) }
        // A pattern is judged on enough names only.
        let recognizes = files.count >= PatternFit.minimumFits
        var logos = await readForRecognizing(first, with: module)
        guard !Task.isCancelled else { return false }
        await take(whatWasReadFor: module.id, recognizing: recognizes)
        for part in stride(from: 0, to: rest.count, by: Self.recognitionReads) {
            let files = Array(rest[part..<min(part + Self.recognitionReads, rest.count)])
            logos += await readForRecognizing(files, with: module)
            guard !Task.isCancelled else { return false }
            let isLast = part + Self.recognitionReads >= rest.count
            await take(whatWasReadFor: module.id, recognizing: recognizes && isLast)
        }
        // Again once the logos are read, so the first answers do not wait for Vision
        // (ADR 0168).
        guard !logos.isEmpty else { return true }
        await readLogosForRecognizing(logos)
        guard !Task.isCancelled else { return false }
        await take(whatWasReadFor: module.id, recognizing: recognizes)
        return true
    }

    /// Plans the rows again with what the documents read so far gave, which may repair the
    /// spelling of names that fit (ADR 0169), after recognizing the pattern of `id` again
    /// where it is `recognizing` and that pattern is still the recognized one.
    private func take(whatWasReadFor id: String, recognizing: Bool) async {
        let replaceable = modules.first { $0.id == id }.map(Self.isReplaceable)
        if recognizing, replaceable == true, await recognizeAgain(id) {
            applyIfStillRecognized(id)
        }
        if recognizing { await recognizeInExamplesAgain(id) }
        replan()
    }

    /// Keeps what an add-on found in a file's contents, to recognize with.
    func keepFound(_ findings: ContentFindings, of item: FileItem, from moduleID: String) {
        foundInContents[moduleID, default: [:]][item.id] = findings
    }

    /// Asks `id` again which templates the folder's names follow, with what the documents
    /// read so far gave, and keeps them as what it recognized; true when the best changed.
    /// The pattern in force is not touched.
    @discardableResult
    func recognizeAgain(_ id: String) async -> Bool {
        guard let module = modules.first(where: { $0.id == id }) else { return false }
        let files = folderItems.filter { !$0.isHidden && !$0.isContainer }
        var found: [String: [String: NameTemplate.Value]] = [:]
        var scored: [String: [String: [ScoredValue]]] = [:]
        for (itemID, findings) in foundInContents[id] ?? [:] where !findings.isEmpty {
            guard let file = files.first(where: { $0.id == itemID }) else { continue }
            if !findings.values.isEmpty { found[file.name] = findings.values }
            if !findings.candidates.isEmpty { scored[file.name] = findings.candidates }
        }
        guard !found.isEmpty || !scored.isEmpty else { return false }
        let names = files.map(\.name)
        guard
            let templates = try? await dependencies.host.derivedTemplates(
                moduleID: id,
                in: NamesInFolder(
                    names: names, folderName: folder.name, years: years(for: module.description),
                    found: found, candidates: scored),
                licence: licence),
            let best = templates.first,
            let index = modules.firstIndex(where: { $0.id == id })
        else { return false }
        let changed = best != modules[index].recognized
        modules[index].recognized = best
        modules[index].candidates = candidates(templates, for: module.description, names: names)
        return changed
    }

    /// Reads the texts of `files` with `module` for recognizing, as many at once as documents
    /// may be read (ADR 0073), from the cache where it can; gives the logos still to read of
    /// those whose text gave no sender.
    private func readForRecognizing(_ files: [FileItem], with module: NameReviewModule) async
        -> [PendingLogo]
    {
        let unread = files.filter { foundInContents[module.id]?[$0.id] == nil }
        return await withTaskGroup(of: PendingLogo?.self) { group in
            var next = unread.makeIterator()
            var logos: [PendingLogo] = []
            func addNext() {
                guard !Task.isCancelled, let file = next.next() else { return }
                group.addTask { await self.readForRecognizing(file, with: module) }
            }
            for _ in 0..<Self.contentReadersAtOnce { addNext() }
            while let logo = await group.next() {
                if let logo { logos.append(logo) }
                addNext()
            }
            return logos
        }
    }

    private func readForRecognizing(_ file: FileItem, with module: NameReviewModule) async
        -> PendingLogo?
    {
        if facts[file.id] == nil {
            facts[file.id] = await dependencies.makeRequest(
                file, folderItems.filter { !$0.isHidden })
        }
        guard let found = try? await contentValues(of: file, from: module) else { return nil }
        // A row may have read the file meanwhile, its logo too: that answer stays.
        guard foundInContents[module.id]?[file.id] == nil else { return nil }
        keepFound(found.findings, of: file, from: module.id)
        return found.logo
    }

    /// Reads `logos` one at a time after the logos queued before, the rows' included, and
    /// keeps what they give as a row's logo is kept (ADR 0073, ADR 0163).
    private func readLogosForRecognizing(_ logos: [PendingLogo]) async {
        let previous = logoReading
        let task = Task {
            await withTaskCancellationHandler {
                await previous?.value
            } onCancel: {
                previous?.cancel()
            }
            for logo in logos {
                guard !Task.isCancelled else { return }
                await readForRecognizing(logo)
            }
        }
        logoReading = task
        await withTaskCancellationHandler {
            await task.value
        } onCancel: {
            task.cancel()
        }
    }

    private func readForRecognizing(_ logo: PendingLogo) async {
        let id = logo.module.id
        guard
            let found = try? await ask(
                id, about: logo.item, kinds: logo.module.description.names.neededContent,
                reading: logo.reading, recognition: logo.recognition),
            !Task.isCancelled
        else { return }
        await dependencies.contentValues?.keep(
            found, of: logo.item, module: id, reading: logo.reading)
        keepFound(found, of: logo.item, from: id)
    }

    /// Takes what `id` recognized as its pattern, while the pattern is still the recognized
    /// one and nothing is applied.
    private func applyIfStillRecognized(_ id: String) {
        guard outcome == nil, let index = modules.firstIndex(where: { $0.id == id }),
            Self.isReplaceable(modules[index])
        else { return }
        applyRecognized(to: &modules[index])
        replan()
    }

    /// At most `limit` of `items`, spread evenly over them, in their order.
    static func spread<Item>(_ items: [Item], atMost limit: Int) -> [Item] {
        guard items.count > limit, limit > 0 else { return items }
        return (0..<limit).map { items[$0 * items.count / limit] }
    }

    /// The templates a module recognized, with how many of the folder's names each fits,
    /// as Treewise's own matcher counts them, not the module.
    func candidates(
        _ templates: [String], for description: AddOnDescription, names: [String],
        fixed: [String: String]? = nil
    ) -> [PatternCandidate] {
        let stems = names.map(ProposedName.stem(of:))
        let fixed = fixed ?? folderValues
        return templates.compactMap { text in
            guard let template = Self.parse(text, for: description) else { return nil }
            let fits = stems.count(where: template.matcher(fixed: fixed))
            return PatternCandidate(text: text, fits: fits, of: stems.count)
        }
    }
}
