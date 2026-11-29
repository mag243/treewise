import Foundation

/// The commands as parts (ADR 0144, ADR 0155): each command an element with its name, its
/// command, its scope and its place in the list; the default a part of the list.
extension CustomCommands {
    private enum Part {
        static let name = "name"
        static let command = "command"
        static let scope = "scope"
        static let place = "place"
        static let defaultCommand = "default"
    }

    /// The list as elements and their parts.
    public var syncElements: [SyncElement: [String: JSONValue]] {
        var elements: [SyncElement: [String: JSONValue]] = [
            .commandList: [Part.defaultCommand: defaultCommand.map { .string($0.id) } ?? .null]
        ]
        for (index, command) in commands.enumerated() {
            var parts: [String: JSONValue] = [
                Part.name: .string(command.name), Part.command: .string(command.command),
                Part.place: .number(Double(index)),
            ]
            parts[Part.scope] = try? JSONValue(encoding: command.scope)
            elements[.command(command.id)] = parts
        }
        return elements
    }

    /// The list from the elements that are there: the commands in the order of their
    /// places, then of their ids; the default the one named, or the first. A command
    /// without a scope that can be read applies to anything.
    public init(syncElements elements: [SyncElement: [String: JSONValue]]) {
        let commands = elements.compactMap { element, parts -> (Double, CustomCommand)? in
            guard case .command(let id) = element,
                case .string(let name)? = parts[Part.name],
                case .string(let command)? = parts[Part.command]
            else { return nil }
            let scope = parts[Part.scope]?.decoded(as: CommandScope.self) ?? .anything
            let place: Double = if case .number(let value)? = parts[Part.place] { value } else { 0 }
            return (place, CustomCommand(id: id, name: name, command: command, scope: scope))
        }
        .sorted { $0.0 != $1.0 ? $0.0 < $1.0 : $0.1.id < $1.1.id }
        .map(\.1)
        let named: String? =
            if case .string(let id)? = elements[.commandList]?[Part.defaultCommand] { id } else {
                nil
            }
        self.init(commands: commands, defaultID: named)
    }
}
