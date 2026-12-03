import Foundation
import TreewiseCore

/// The settings every device shares, the saved patterns, the commands and the Recognition
/// list, as they are taken over from the records (ADR 0144, ADR 0155, ADR 0159).
extension SettingsSync {
    /// The saved patterns the records hold.
    func knownPatterns() -> [SavedPattern] {
        let values = Self.elements(of: shared.merged).filter {
            if case .pattern = $0.key { return true }
            return false
        }.compactMapValues(SyncParts.values)
        return values.isEmpty ? [] : SavedPatterns(syncElements: values).patterns
    }

    /// The changes `taken` brings to the shared settings, a damaged command or pattern
    /// staying as this device has it.
    func sharedChanges(_ taken: [SyncRecord]) -> [Change] {
        var changes: [Change] = []
        let elements = Set(taken.map(\.key.element))
        let all = Self.elements(of: shared.merged)
        if elements.contains(where: \.isCommand) {
            let commands = all.filter(\.key.isCommand).compactMapValues(SyncParts.values)
            let taken = CustomCommands(syncElements: commands, keeping: localCommands)
            localCommands = taken
            changes.append(.customCommands(taken))
        }
        if elements.contains(where: \.isRecognition) {
            let list = all.filter(\.key.isRecognition).compactMapValues(SyncParts.values)
            let taken = RecognitionList(syncElements: list, keeping: localRecognition)
            localRecognition = taken
            changes.append(.recognition(taken))
        }
        if elements.contains(where: \.isPattern) {
            let patterns = all.filter(\.key.isPattern).compactMapValues(SyncParts.values)
            let taken = SavedPatterns(syncElements: patterns, keeping: localPatterns)
            localPatterns = taken
            changes.append(.savedPatterns(taken))
        }
        for id in Set(elements.compactMap(\.templateID)).sorted() {
            let records = all.filter { $0.key.templateID == id }
            changes.append(
                .template(id: id, template: FolderTemplate(syncID: id, records: records)))
        }
        return changes
    }
}
