import Observation
import TreewiseCore

/// Which programs of the user's commands the user's shell does not find on this Mac, so
/// those commands are left out of the menus (ADR 0155). A check asks for every program of
/// every command once; when the shell does not answer, nothing counts as missing, so every
/// command is offered.
@MainActor
@Observable
public final class CommandAvailability {
    /// The programs the shell did not find at the last check.
    public private(set) var missing: Set<String> = []

    @ObservationIgnored private let find: @Sendable ([String]) async -> Set<String>?
    /// Counts the checks, so an earlier one that answers late changes nothing.
    @ObservationIgnored private var generation = 0

    /// Availability found with `find`, which returns the programs of the ones given that the
    /// shell finds, or nil when it did not answer.
    public init(find: @escaping @Sendable ([String]) async -> Set<String>?) {
        self.find = find
    }

    /// Asks again for the programs of `commands`.
    public func check(_ commands: CustomCommands) async {
        generation += 1
        let checking = generation
        var seen: Set<String> = []
        let programs = commands.commands.flatMap(\.text.programs).filter {
            seen.insert($0).inserted
        }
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
