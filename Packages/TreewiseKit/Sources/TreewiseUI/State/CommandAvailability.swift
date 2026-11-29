import Observation
import TreewiseCore

/// Which programs of the user's commands the user's shell does not find on this Mac, so
/// those commands are left out of the menus (ADR 0155). A check asks for every program of
/// every command once, and asks nothing when the programs are those it asked for last, as
/// after a new name or scope; when the shell does not answer, nothing counts as missing, so
/// every command is offered.
@MainActor
@Observable
public final class CommandAvailability {
    /// The programs the shell did not find at the last check.
    public private(set) var missing: Set<String> = []

    @ObservationIgnored private let find: @Sendable ([String]) async -> Set<String>?
    /// Counts the checks, so an earlier one that answers late changes nothing.
    @ObservationIgnored private var generation = 0
    /// The programs the last check asked for.
    @ObservationIgnored private var asked: [String]?

    /// Availability found with `find`, which returns the programs of the ones given that the
    /// shell finds, or nil when it did not answer.
    public init(find: @escaping @Sendable ([String]) async -> Set<String>?) {
        self.find = find
    }

    /// Asks for the programs of `commands` when they changed since the last check, or
    /// `again`, as when Treewise becomes active and a tool may have been installed.
    public func check(_ commands: CustomCommands, again: Bool = false) async {
        var seen: Set<String> = []
        let programs = commands.commands.flatMap(\.text.programs).filter {
            seen.insert($0).inserted
        }
        guard again || programs != asked else { return }
        asked = programs
        generation += 1
        let checking = generation
        guard !programs.isEmpty else {
            missing = []
            return
        }
        let found = await find(programs)
        guard checking == generation else { return }
        missing = found.map { Set(programs).subtracting($0) } ?? []
    }

    /// The programs of `command` the shell did not find, in its order.
    public func missingPrograms(of command: CustomCommand) -> [String] {
        command.text.programs.filter(missing.contains)
    }
}
