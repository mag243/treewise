import Testing
import TreewiseCore
import TreewiseUI

/// Which commands' programs the user's shell does not find (ADR 0155).
@MainActor
@Suite struct CommandAvailabilityTests {
    private func commands(_ lines: String...) -> CustomCommands {
        var commands = CustomCommands()
        for line in lines { _ = commands.add(name: line, command: line) }
        return commands
    }

    @Test func notesTheProgramsTheShellDoesNotFind() async {
        let availability = CommandAvailability { _ in ["claude", "cd"] }
        await availability.check(commands("claude", "cd {repo:path} && lazygit"))
        #expect(availability.missing == ["lazygit"])
    }

    @Test func asksForEachProgramOnce() async {
        let asked = AskedPrograms()
        let availability = CommandAvailability { programs in
            await asked.note(programs)
            return Set(programs)
        }
        await availability.check(commands("claude", "claude -c", "git pull | less"))
        #expect(await asked.all == [["claude", "git", "less"]])
    }

    @Test func aShellThatDoesNotAnswerLeavesEveryCommandOffered() async {
        let availability = CommandAvailability { _ in nil }
        await availability.check(commands("claude"))
        #expect(availability.missing.isEmpty)
    }

    @Test func theSameProgramsAreNotAskedAgain() async {
        let asked = AskedPrograms()
        let availability = CommandAvailability { programs in
            await asked.note(programs)
            return []
        }
        await availability.check(commands("claude"))
        var renamed = commands("claude")
        renamed.rename(renamed.commands[0].id, to: "Claude Code")
        await availability.check(renamed)
        #expect(await asked.all.count == 1, "a new name or scope asks the shell nothing")
        #expect(availability.missing == ["claude"])
    }

    @Test func askingAgainOnPurposeAsksTheShell() async {
        let asked = AskedPrograms()
        let availability = CommandAvailability { programs in
            await asked.note(programs)
            return Set(programs)
        }
        await availability.check(commands("claude"))
        await availability.check(commands("claude"), again: true)
        #expect(await asked.all.count == 2, "as when Treewise becomes active")
    }

    @Test func noCommandsAsksNothing() async {
        let asked = AskedPrograms()
        let availability = CommandAvailability { programs in
            await asked.note(programs)
            return []
        }
        await availability.check(CustomCommands())
        #expect(await asked.all.isEmpty)
    }
}

/// The programs a check asked for, in order.
private actor AskedPrograms {
    private(set) var all: [[String]] = []
    func note(_ programs: [String]) { all.append(programs) }
}
