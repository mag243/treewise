import TreewiseCore
import TreewiseModuleInterface

/// A file whose text gave a module no sender, so its logo is still to be read (ADR 0163).
struct PendingLogo: Sendable {
    let item: FileItem
    let module: NameReviewModule
    /// How the text was read, which the logo's answer is kept under.
    let reading: ContentReading
    let recognition: RecognitionList
    /// What the text gave, shown until the logo is read.
    let found: [String: NameTemplate.Value]
}

/// Reading the logos after every file's text, beside the rounds, so the overview never
/// waits for one: the model that reads them may take many seconds to load once (ADR 0163).
extension NameReviewModel {
    /// Reads `logos` after those queued before; stopping cancels them all.
    func queueLogos(_ logos: [PendingLogo]) {
        guard !logos.isEmpty else { return }
        let previous = logoReading
        logoReading = Task {
            await withTaskCancellationHandler {
                await previous?.value
            } onCancel: {
                previous?.cancel()
            }
            await readLogos(logos)
        }
    }

    /// Reads the logos, as many at once as documents may be read (ADR 0073); once
    /// cancelled, none of the rest.
    private func readLogos(_ logos: [PendingLogo]) async {
        let sent = await withTaskGroup(of: Void.self) { group in
            var next = logos.makeIterator()
            var sent = 0
            func addNext() {
                guard !Task.isCancelled, let logo = next.next() else { return }
                sent += 1
                group.addTask {
                    await self.read(logo)
                    await self.finishReading()
                }
            }
            for _ in 0..<Self.contentReadersAtOnce { addNext() }
            while await group.next() != nil { addNext() }
            return sent
        }
        readingCount -= logos.count - sent
    }

    /// Reads a file's logo and keeps what the module then finds, as the answer for the
    /// file's contents. A new sender joins the file's row only while the user has not
    /// touched it: what the user did stays as the user left it.
    private func read(_ logo: PendingLogo) async {
        let item = logo.item
        let id = logo.module.id
        do {
            let found = try await ask(
                id, about: item, kinds: logo.module.description.names.neededContent,
                reading: logo.reading, recognition: logo.recognition)
            // Stopped while reading, the file keeps nothing, so its logo is read next time.
            guard !Task.isCancelled else { return }
            await dependencies.contentValues?.keep(
                found, of: item, module: id, reading: logo.reading)
            keepFound(found, of: item, from: id)
            // The module as it is now: its pattern may have changed while the logo was read.
            guard found != logo.found, mayChange(item.id),
                let module = modules.first(where: { $0.id == id }), module.isOn
            else { return }
            let values = try await fieldValues(of: item, from: module, found: found)
            guard mayChange(item.id) else { return }
            answers[item.id, default: [:]][id] = values
            refreshProposals(of: item, from: id)
            refreshConflicts()
        } catch {
            Self.logger.error("Reading a logo gave no answer: \(String(describing: error))")
        }
    }

    /// Whether a late answer may change the row of `id`: not once the names are applied,
    /// nor when the user touched it.
    private func mayChange(_ id: FileItem.ID) -> Bool {
        outcome == nil && session?.entry(id)?.isTouchedByUser == false
    }
}
