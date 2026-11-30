/// The text of each command this Mac has seen, so a command whose text came from outside it,
/// through sync, asks before it runs (ADR 0155). What the user makes or changes here counts as
/// seen; so does a command the user chose to run after it asked. Kept on this Mac only, never
/// synced, so a change in the cloud drive cannot mark itself seen.
///
/// Invariant: it holds only commands of the list it last followed.
public struct ApprovedCommands: Codable, Hashable, Sendable {
    /// Whether a command may run without asking.
    public enum Standing: Hashable, Sendable {
        /// Its text is the one this Mac saw.
        case approved
        /// Its text changed outside this Mac; `previous` is the one this Mac saw.
        case changed(previous: String)
        /// It came from outside this Mac, which never saw a text of it.
        case new
    }

    private var texts: [CustomCommand.ID: String]

    /// Every command of `commands` seen, as when this Mac kept no approvals yet.
    public init(approving commands: CustomCommands) {
        texts = Dictionary(
            commands.commands.map { ($0.id, $0.command) }, uniquingKeysWith: { first, _ in first })
    }

    /// Whether `command` may run without asking.
    public func standing(of command: CustomCommand) -> Standing {
        guard let seen = texts[command.id] else { return .new }
        return seen == command.command ? .approved : .changed(previous: seen)
    }

    /// Marks the text of `command` seen, as when the user chose to run it.
    public mutating func approve(_ command: CustomCommand) {
        texts[command.id] = command.command
    }

    /// Follows a change of the list from `old` to `new`. `madeHere`, every text of `new`
    /// that is not in `old` is seen, and no other; from outside, none is. A command not in
    /// `new` is forgotten.
    public mutating func follow(_ old: CustomCommands, to new: CustomCommands, madeHere: Bool) {
        let kept = Set(new.commands.map(\.id))
        texts = texts.filter { kept.contains($0.key) }
        guard madeHere else { return }
        let before = Dictionary(
            old.commands.map { ($0.id, $0.command) }, uniquingKeysWith: { first, _ in first })
        for command in new.commands where before[command.id] != command.command {
            texts[command.id] = command.command
        }
    }
}
