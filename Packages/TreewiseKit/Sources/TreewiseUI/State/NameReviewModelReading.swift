import Foundation
import TreewiseCore
import TreewiseFileSystem
import TreewiseModuleInterface
import os

/// Asking the modules for values (ADR 0057, ADR 0073).
extension NameReviewModel {
    /// The most requests open at once for an add-on that reads only names (ADR 0073).
    static let nameReadersAtOnce = 4
    /// The most documents read at once, by every queue together (ADR 0073).
    static let contentReadersAtOnce = ContentExtractor.documentsAtOnce

    /// Reads the folder and the add-ons again, and asks every add-on that gave no answer,
    /// after a problem kept the review from them.
    public func retry() async {
        stop()
        moduleFailed = false
        await start()
    }

    /// Asks each module about its files, the modules at the same time and each within its
    /// limit, the selected file first (ADR 0073) and then the files selected as examples
    /// (ADR 0175). A round starts when the one before it is
    /// done, so an older answer never replaces a newer one; one that fails leaves the rest.
    /// Cancelling a round cancels the rounds it waits for too, and every request a
    /// cancelled round does not send leaves `readingCount`.
    func ask(_ pending: [(item: FileItem, module: NameReviewModule)]) {
        guard !pending.isEmpty else { return }
        let previous = reading
        readingCount += pending.count
        let selected = pending.filter { $0.item.id == selectedID }
        let exampleIDs = Set(examples.map(\.id))
        let others = pending.filter { $0.item.id != selectedID }
        let ordered =
            selected + others.filter { exampleIDs.contains($0.item.id) }
            + others.filter { !exampleIDs.contains($0.item.id) }
        var queues: [[(item: FileItem, module: NameReviewModule)]] = []
        for request in ordered {
            if let index = queues.firstIndex(where: { $0.first?.module.id == request.module.id }) {
                queues[index].append(request)
            } else {
                queues.append([request])
            }
        }
        reading = Task {
            await withTaskCancellationHandler {
                await previous?.value
            } onCancel: {
                previous?.cancel()
            }
            guard !Task.isCancelled else {
                readingCount -= pending.count
                return
            }
            await withTaskGroup(of: Void.self) { group in
                for queue in queues { group.addTask { await self.read(queue) } }
            }
        }
    }

    /// Asks one module about its files, keeping its limit of requests open, and then leaves
    /// the logos the files' text left to read to be read beside the rounds, so neither a
    /// file's text nor a later round waits for a logo (ADR 0163).
    private func read(_ queue: [(item: FileItem, module: NameReviewModule)]) async {
        guard let module = queue.first?.module else { return }
        let limit =
            module.description.names.neededContent.isEmpty
            ? Self.nameReadersAtOnce : Self.contentReadersAtOnce
        let (sent, logos) = await withTaskGroup(of: PendingLogo?.self) { group in
            var next = queue.makeIterator()
            var sent = 0
            var logos: [PendingLogo] = []
            func addNext() {
                guard !Task.isCancelled, let request = next.next() else { return }
                sent += 1
                group.addTask {
                    let logo = await self.read(request.item, request.module)
                    // The logo counts as reading before the text stops counting, so the
                    // overview never looks done in between.
                    if logo != nil { await self.startReading() }
                    await self.finishReading()
                    return logo
                }
            }
            for _ in 0..<limit { addNext() }
            while let logo = await group.next() {
                if let logo { logos.append(logo) }
                addNext()
            }
            return (sent, logos)
        }
        // What a cancelled round did not send is not read either.
        readingCount -= queue.count - sent
        queueLogos(logos)
    }

    /// Waits for one of the `contentReadersAtOnce` places to read a document, which the rows,
    /// recognizing and the logos share.
    func takeReadingSlot() async {
        guard readingSlotsInUse >= Self.contentReadersAtOnce else {
            readingSlotsInUse += 1
            return
        }
        await withCheckedContinuation { waitingForReadingSlot.append($0) }
    }

    /// Gives a place back, to the first that waits for one.
    func giveReadingSlot() {
        if waitingForReadingSlot.isEmpty {
            readingSlotsInUse -= 1
        } else {
            waitingForReadingSlot.removeFirst().resume()
        }
    }

    func startReading() { readingCount += 1 }

    func finishReading() { readingCount -= 1 }

    /// The values without those that cannot be written, such as a date that is no day;
    /// an add-on's answer comes from another process (ADR 0057).
    static func wellFormed(_ values: [[String: NameTemplate.Value]]) -> [[String: NameTemplate
        .Value]]
    {
        values.map { reading in
            let kept = reading.filter(\.value.isWellFormed)
            if kept.count < reading.count {
                logger.error("An add-on gave a value that cannot be written; it is left out")
            }
            return kept
        }
    }

    /// Asks a module about a file and shows its answer; returns the logo still to read.
    private func read(_ item: FileItem, _ module: NameReviewModule) async -> PendingLogo? {
        do {
            let found = try await contentValues(of: item, from: module)
            keepFound(found.findings, of: item, from: module.id)
            let values = try await fieldValues(of: item, from: module, found: found.findings)
            answers[item.id, default: [:]][module.id] = values
            refreshProposals(of: item, from: module.id)
            refreshConflicts()
            return found.logo
        } catch {
            Self.logger.error("A module gave no answer: \(String(describing: error))")
            moduleFailed = true
            return nil
        }
    }

    /// What a module proposes for a file from its name and its folder, with what it
    /// `found` in the file's contents.
    func fieldValues(
        of item: FileItem, from module: NameReviewModule, found: ContentFindings
    ) async throws -> [[String: NameTemplate.Value]] {
        let visible = folderItems.filter { !$0.isHidden }
        var request = await dependencies.makeRequest(item, visible)
        request.folderName = folder.name
        request.pattern = module.template?.text
        request.licence = licence
        request.contentValues = found.values
        request.contentCandidates = found.candidates
        return Self.wellFormed(
            try await dependencies.host.fieldValues(moduleID: module.id, request: request))
    }

    /// What a module finds in a file's contents, in a step that sees no names (ADR 0059),
    /// with the user's Recognition list (ADR 0159); none for a module that reads no contents
    /// or may not work, as without a licence, before this Mac said that add-ons read
    /// documents' text (ADR 0161), for a file of a type it does not read the
    /// contents of, and for an item without contents. What it found before with the same
    /// pages and list is taken from the cache, and what it finds now is kept, an empty
    /// answer too, so a file it finds nothing in is not read again; a failure throws before
    /// anything is kept. When the text gives no sender, the logo is left to read after
    /// every file's text (ADR 0163), and nothing is kept until it is read.
    func contentValues(of item: FileItem, from module: NameReviewModule) async throws
        -> (findings: ContentFindings, logo: PendingLogo?)
    {
        let names = module.description.names
        guard !names.neededContent.isEmpty, mayWork(module.id), dependencies.readsContents(),
            let type = facts[item.id]?.contentType,
            ModuleScope.handles(contentTypes: names.contentReadTypes, contentType: type)
        else { return (ContentFindings(), nil) }
        let cache = dependencies.contentValues
        let recognition = dependencies.recognition()
        let languages = DocumentLanguages.inUse(
            known: Array(names.builtInWords.keys), preferred: dependencies.preferredLanguages(),
            turnedOff: recognition.turnedOffLanguages)
        let reading = ContentReading(
            pages: names.contentPages, recognition: recognition.digest, languages: languages)
        if let kept = await cache?.findings(of: item, module: module.id, reading: reading) {
            return (kept, nil)
        }
        // The pictures of the first page only when the text gives no sender
        // (ADR 0163): recognizing them is the costly part.
        let logo: Set<ModuleContentKind> = [.pictureText]
        let findings = try await ask(
            module.id, about: item, kinds: names.neededContent.subtracting(logo),
            reading: reading, recognition: recognition)
        if findings.values[Self.senderKey] == nil, !names.neededContent.isDisjoint(with: logo) {
            let pending = PendingLogo(
                item: item, module: module, reading: reading, recognition: recognition,
                found: findings)
            return (findings, pending)
        }
        await cache?.keep(findings, of: item, module: module.id, reading: reading)
        return (findings, nil)
    }

    /// The field a logo's text can fill.
    private static let senderKey = "sender"

    /// What `moduleID` finds in `item`'s content of `kinds`; nothing for no content.
    func ask(
        _ moduleID: String, about item: FileItem, kinds: Set<ModuleContentKind>,
        reading: ContentReading, recognition: RecognitionList
    ) async throws -> ContentFindings {
        guard !kinds.isEmpty else { return ContentFindings() }
        await takeReadingSlot()
        defer { giveReadingSlot() }
        guard var request = await dependencies.makeContentRequest(item, kinds, reading.pages),
            !request.content.isEmpty
        else { return ContentFindings() }
        request.licence = licence
        request.recognition = recognition
        request.languages = reading.languages
        return try await dependencies.host.contentFindings(moduleID: moduleID, request: request)
            .wellFormed
    }

    /// Reads the folder's items, those of the files being named among them: a file named
    /// for a folder it is about to go to counts as one of that folder's, as it does once it
    /// is there, for its name not to clash with theirs (ADR 0188).
    func readFolder() async {
        startProblem = nil
        do {
            let contents = try await folderContents()
            folderItems =
                contents + selection.filter { item in !contents.contains { $0.id == item.id } }
        } catch {
            Self.logger.error("The folder could not be read: \(String(describing: error))")
            folderItems = []
            startProblem = .folderUnreadable
        }
    }

    /// The names of `visible` a pattern is recognized in, and how many were left out:
    /// subfolders get no names proposed, so they do not count against a pattern; nor do the
    /// files being named, which get the folder's pattern (ADR 0194).
    func namesToRecognize(in visible: [FileItem]) -> (names: [String], leftOut: Int) {
        let named = scope == .selection ? Set(selection.map(\.id)) : []
        let names = visible.filter { !$0.isContainer && !named.contains($0.id) }.map(\.name)
        return (names, visible.count { named.contains($0.id) })
    }

    /// The folder's items as they are now; none for a folder still to be made (ADR 0189).
    func folderContents() async throws -> [FileItem] {
        isToBeMade ? [] : try await dependencies.operations.contents(of: folder.id)
    }
}
