import Foundation
import TreewiseCore

/// The user's commands in sync, as the saved patterns (ADR 0144, ADR 0155).
extension SettingsSync {
    /// The user changed their commands from `before` to `after` (ADR 0155). When the records
    /// hold no command yet, the whole list is recorded.
    public func commandsChanged(from before: CustomCommands?, to after: CustomCommands) async {
        localCommands = after
        let recorded = shared.merged.keys.contains { $0.element.isCommand }
        let base = recorded ? before?.syncElements ?? [:] : [:]
        await recordShared(SyncParts.changes(from: base, to: after.syncElements))
    }

    /// The user changed their Recognition list from `before` to `after` (ADR 0159). When the
    /// records hold no list yet, the whole list is recorded.
    public func recognitionChanged(from before: RecognitionList?, to after: RecognitionList)
        async
    {
        localRecognition = after
        let recorded = shared.merged.keys.contains { $0.element.isRecognition }
        let base = recorded ? before?.syncElements ?? [:] : [:]
        await recordShared(SyncParts.changes(from: base, to: after.syncElements))
    }

    /// The elements of the commands no record holds by their name and command; with none
    /// recorded yet, the list's own element too, for its default.
    func freshElements(of commands: CustomCommands) -> [SyncElement: [String: JSONValue]] {
        let records = Self.elements(of: shared.merged).filter(\.key.isCommand)
        let known = CustomCommands(syncElements: records.compactMapValues(SyncParts.values))
        let names = Set(known.commands.map { [$0.name, $0.command] })
        let fresh = Set(
            commands.commands.filter { !names.contains([$0.name, $0.command]) }.map(\.id))
        return commands.syncElements.filter { element, _ in
            switch element {
            case .command(let id): fresh.contains(id)
            case .commandList: records.isEmpty
            default: false
            }
        }
    }
}
