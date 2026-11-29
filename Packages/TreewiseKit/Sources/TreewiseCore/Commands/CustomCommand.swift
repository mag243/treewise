/// A command the user keeps under a name, run in the terminal in a folder (ADR 0155).
public struct CustomCommand: Codable, Hashable, Sendable, Identifiable {
    /// A stable id, which means nothing outside the list.
    public let id: String
    /// The name it shows under in the menus.
    public var name: String
    /// The shell command with its keywords, as the user wrote it.
    public var command: String
    /// Which items it applies to.
    public var scope: CommandScope

    /// Creates a command.
    public init(id: String, name: String, command: String, scope: CommandScope) {
        self.id = id
        self.name = name
        self.command = command
        self.scope = scope
    }

    /// The command read for its keywords.
    public var text: CommandText { CommandText(command) }
}
