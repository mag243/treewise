import Foundation
import TreewiseCore
import TreewiseFileSystem
import TreewiseModuleInterface
import os

/// Asking the modules for values (ADR 0057, ADR 0073).
extension NameReviewModel {
    /// The most requests open at once for an add-on that reads only names (ADR 0073).
    static let nameReadersAtOnce = 4
    /// The most for one that reads contents, which takes memory and processor time.
    static let contentReadersAtOnce = 2

    /// Reads the folder and the add-ons again, and asks every add-on that gave no answer,
    /// after a problem kept the review from them.
    public func retry() async {
        stop()
        moduleFailed = false
        await start()
    }

    /// Asks each module about its files, the modules at the same time and each within its
    /// limit, the selected file first (ADR 0073). A round starts when the one before it is
    /// done, so an older answer never replaces a newer one; one that fails leaves the rest.
    /// Cancelling a round cancels the rounds it waits for too, and every request a
    /// cancelled round does not send leaves `readingCount`.
    func ask(_ pending: [(item: FileItem, module: NameReviewModule)]) {
        guard !pending.isEmpty else { return }
        let previous = reading
        readingCount += pending.count
        let selected = pending.filter { $0.item.id == selectedID }
        let ordered = selected + pending.filter { $0.item.id != selectedID }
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

    /// Asks one module about its files, keeping its limit of requests open.
    private func read(_ queue: [(item: FileItem, module: NameReviewModule)]) async {
        guard let module = queue.first?.module else { return }
        let limit =
            module.description.names.neededContent.isEmpty
            ? Self.nameReadersAtOnce : Self.contentReadersAtOnce
        let sent = await withTaskGroup(of: Void.self) { group in
            var next = queue.makeIterator()
            var sent = 0
            func addNext() {
                guard !Task.isCancelled, let request = next.next() else { return }
                sent += 1
                group.addTask {
                    await self.read(request.item, request.module)
                    await self.finishReading()
                }
            }
            for _ in 0..<limit { addNext() }
            while await group.next() != nil { addNext() }
            return sent
        }
        // What a cancelled round did not send is not read either.
        readingCount -= queue.count - sent
    }

    private func finishReading() { readingCount -= 1 }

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

    private func read(_ item: FileItem, _ module: NameReviewModule) async {
        let visible = folderItems.filter { !$0.isHidden }
        var request = await dependencies.makeRequest(item, visible)
        request.folderName = folder.name
        request.pattern = module.template?.text
        request.licence = licence
        do {
            request.contentValues = try await contentValues(of: item, from: module)
            let values = try await dependencies.host.fieldValues(
                moduleID: module.id, request: request)
            answers[item.id, default: [:]][module.id] = Self.wellFormed(values)
            refreshProposals(of: item, from: module.id)
            refreshConflicts()
        } catch {
            Self.logger.error("A module gave no answer: \(String(describing: error))")
            moduleFailed = true
        }
    }

    /// What a module finds in a file's contents, in a step that sees no names (ADR 0059),
    /// with the user's Recognition list (ADR 0159); none for a module that reads no contents
    /// or may not work, as without a licence, before this Mac said that add-ons read
    /// documents' text (ADR 0161), for a file of a type it does not read the
    /// contents of, and for an item without contents. What it found before with the same
    /// pages and list is taken from the cache, and what it finds now is kept, an empty
    /// answer too, so a file it finds nothing in is not read again; a failure throws before
    /// anything is kept.
    private func contentValues(of item: FileItem, from module: NameReviewModule) async throws
        -> [String: NameTemplate.Value]
    {
        let names = module.description.names
        guard !names.neededContent.isEmpty, mayWork(module.id), dependencies.readsContents(),
            let type = facts[item.id]?.contentType,
            ModuleScope.handles(contentTypes: names.contentReadTypes, contentType: type)
        else { return [:] }
        let cache = dependencies.contentValues
        let recognition = dependencies.recognition()
        let languages = DocumentLanguages.inUse(
            known: Array(names.builtInWords.keys), preferred: dependencies.preferredLanguages(),
            turnedOff: recognition.turnedOffLanguages)
        let reading = ContentReading(
            pages: names.contentPages, recognition: recognition.digest, languages: languages)
        if let kept = await cache?.values(of: item, module: module.id, reading: reading) {
            return kept
        }
        // The pictures at the top of the first page only when the text gives no sender
        // (ADR 0163): recognizing them is the costly part.
        let logo: Set<ModuleContentKind> = [.headerPictureText]
        var values = try await ask(
            module.id, about: item, kinds: names.neededContent.subtracting(logo),
            reading: reading, recognition: recognition)
        if values[Self.senderKey] == nil, !names.neededContent.isDisjoint(with: logo) {
            values = try await ask(
                module.id, about: item, kinds: names.neededContent, reading: reading,
                recognition: recognition)
        }
        await cache?.keep(values, of: item, module: module.id, reading: reading)
        return values
    }

    /// The field a logo's text can fill.
    private static let senderKey = "sender"

    /// What `moduleID` finds in `item`'s content of `kinds`; nothing for no content.
    private func ask(
        _ moduleID: String, about item: FileItem, kinds: Set<ModuleContentKind>,
        reading: ContentReading, recognition: RecognitionList
    ) async throws -> [String: NameTemplate.Value] {
        guard !kinds.isEmpty,
            var request = await dependencies.makeContentRequest(item, kinds, reading.pages),
            !request.content.isEmpty
        else { return [:] }
        request.licence = licence
        request.recognition = recognition
        request.languages = reading.languages
        return try await dependencies.host.contentValues(moduleID: moduleID, request: request)
            .filter(\.value.isWellFormed)
    }
}
