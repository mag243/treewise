import Foundation

/// The user's list of commands, in their order, one of them the default that ⌥⌃⌘T runs
/// (ADR 0155). The list may be empty; then there is no default.
///
/// Invariant: the default is one of the commands, and there is one whenever the list is
/// not empty; no two commands have the same name, whatever their capitals.
public struct CustomCommands: Codable, Hashable, Sendable {
    /// Why a change to the list is not made.
    public enum Problem: Error, Hashable, Sendable {
        /// A command needs a name to show under.
        case emptyName
        /// Another command has the name, so a menu could not tell the two apart.
        case nameTaken
    }

    /// The commands, in the user's order.
    public private(set) var commands: [CustomCommand]
    private var defaultID: CustomCommand.ID?

    /// An empty list.
    public init() {
        commands = []
        defaultID = nil
    }

    /// A list of `commands`; one whose name an earlier one has, as two devices can each
    /// give, gets the next free number after it.
    init(commands: [CustomCommand], defaultID: CustomCommand.ID?) {
        var unique: [CustomCommand] = []
        for var command in commands {
            command.name = Self.free(command.name, among: unique.map(\.name))
            unique.append(command)
        }
        self.commands = unique
        let named = defaultID.flatMap { id in unique.contains { $0.id == id } ? id : nil }
        self.defaultID = named ?? unique.first?.id
    }

    private enum CodingKeys: String, CodingKey {
        case commands, defaultID
    }

    /// Reads a stored list, keeping its invariant.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            commands: try container.decode([CustomCommand].self, forKey: .commands),
            defaultID: try container.decodeIfPresent(CustomCommand.ID.self, forKey: .defaultID))
    }

    /// The command ⌥⌃⌘T runs; nil with no commands.
    public var defaultCommand: CustomCommand? {
        commands.first { $0.id == defaultID }
    }

    /// Adds a command at the end for anything, and returns its id; the first becomes the
    /// default. A name another command has gets the next free number after it.
    public mutating func add(name: String, command: String) -> Result<CustomCommand.ID, Problem> {
        let name = Self.trimmed(name)
        guard !name.isEmpty else { return .failure(.emptyName) }
        let added = CustomCommand(
            id: UUID().uuidString, name: Self.free(name, among: commands.map(\.name)),
            command: Self.trimmed(command), scope: .anything)
        commands.append(added)
        if defaultID == nil { defaultID = added.id }
        return .success(added.id)
    }

    /// Gives a command another name; returns why not, or nil when it did.
    @discardableResult
    public mutating func rename(_ id: CustomCommand.ID, to name: String) -> Problem? {
        let name = Self.trimmed(name)
        guard !name.isEmpty else { return .emptyName }
        let others = commands.filter { $0.id != id }.map(\.name)
        guard !others.contains(where: { Self.isSame($0, name) }) else { return .nameTaken }
        update(id) { $0.name = name }
        return nil
    }

    /// Changes what a command runs.
    public mutating func change(_ id: CustomCommand.ID, command: String) {
        update(id) { $0.command = Self.trimmed(command) }
    }

    /// Changes which items a command applies to.
    public mutating func change(_ id: CustomCommand.ID, scope: CommandScope) {
        update(id) { $0.scope = scope }
    }

    /// Removes a command; the first left becomes the default when it was.
    public mutating func remove(_ id: CustomCommand.ID) {
        commands.removeAll { $0.id == id }
        if !commands.contains(where: { $0.id == defaultID }) { defaultID = commands.first?.id }
    }

    /// Makes a command of the list the default.
    public mutating func makeDefault(_ id: CustomCommand.ID) {
        if commands.contains(where: { $0.id == id }) { defaultID = id }
    }

    /// Moves commands, as a list that is dragged in order does.
    public mutating func move(fromOffsets source: IndexSet, toOffset destination: Int) {
        let moving = source.map { commands[$0] }
        let before = source.filter { $0 < destination }.count
        for index in source.sorted(by: >) { commands.remove(at: index) }
        commands.insert(contentsOf: moving, at: destination - before)
    }

    private mutating func update(_ id: CustomCommand.ID, _ change: (inout CustomCommand) -> Void) {
        if let index = commands.firstIndex(where: { $0.id == id }) { change(&commands[index]) }
    }

    /// Whether two names are the same to a reader of a menu: capitals aside.
    private static func isSame(_ one: String, _ other: String) -> Bool {
        one.compare(other, options: .caseInsensitive) == .orderedSame
    }

    /// `name`, or `name 2`, `name 3`, … the first that none of `taken` is.
    private static func free(_ name: String, among taken: [String]) -> String {
        var candidate = name
        var number = 1
        while taken.contains(where: { isSame($0, candidate) }) {
            number += 1
            candidate = "\(name) \(number)"
        }
        return candidate
    }

    private static func trimmed(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespaces)
    }
}
