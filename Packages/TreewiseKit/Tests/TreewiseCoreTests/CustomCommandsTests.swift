import Testing
import TreewiseCore

/// The user's list of commands, one of them the default that ⌥⌃⌘T runs (ADR 0155).
@Suite struct CustomCommandsTests {
    private func list(_ names: String...) -> CustomCommands {
        var commands = CustomCommands()
        for name in names { _ = commands.add(name: name, command: name.lowercased()) }
        return commands
    }

    @Test func startsEmptyWithoutADefault() {
        let commands = CustomCommands()
        #expect(commands.commands.isEmpty)
        #expect(commands.defaultCommand == nil)
    }

    @Test func addsACommandWithoutSpacesAtItsEndsForAnything() throws {
        var commands = CustomCommands()
        let id = try commands.add(name: " Claude Code ", command: " claude ").get()
        #expect(
            commands.commands == [
                CustomCommand(id: id, name: "Claude Code", command: "claude", scope: .anything)
            ])
    }

    @Test func aCommandNeedsAName() {
        var commands = CustomCommands()
        #expect(commands.add(name: " ", command: "claude") == .failure(.emptyName))
        #expect(commands.commands.isEmpty)
    }

    @Test func theFirstCommandBecomesTheDefault() {
        let commands = list("Claude", "Lazygit")
        #expect(commands.defaultCommand?.name == "Claude")
    }

    @Test func makesAnotherTheDefault() {
        var commands = list("Claude", "Lazygit")
        commands.makeDefault(commands.commands[1].id)
        #expect(commands.defaultCommand?.name == "Lazygit")
    }

    @Test func removingTheDefaultMakesTheFirstLeftTheDefault() {
        var commands = list("Claude", "Lazygit", "Zip")
        commands.remove(commands.commands[0].id)
        #expect(commands.defaultCommand?.name == "Lazygit")
    }

    @Test func removingTheLastLeavesAnEmptyListWithoutADefault() {
        var commands = list("Claude")
        commands.remove(commands.commands[0].id)
        #expect(commands.commands.isEmpty)
        #expect(commands.defaultCommand == nil)
    }

    @Test func renamesAndChangesACommand() {
        var commands = list("Claude")
        let id = commands.commands[0].id
        #expect(commands.rename(id, to: " Claude Code ") == nil)
        commands.change(id, command: " claude --continue ")
        let scope = CommandScope(folders: true, folderNames: "*", files: false, fileNames: "*")
        commands.change(id, scope: scope)
        #expect(
            commands.commands[0]
                == CustomCommand(
                    id: id, name: "Claude Code", command: "claude --continue", scope: scope))
    }

    @Test func aCommandKeepsItsNameWhenRenamedToNothing() {
        var commands = list("Claude")
        #expect(commands.rename(commands.commands[0].id, to: "  ") == .emptyName)
        #expect(commands.commands[0].name == "Claude")
    }

    @Test func movesCommandsAsAListDraggedInOrder() {
        var commands = list("A", "B", "C")
        commands.move(fromOffsets: [0], toOffset: 3)
        #expect(commands.commands.map(\.name) == ["B", "C", "A"])
    }

    @Test func readsTheCommandsText() {
        let commands = list("Claude")
        #expect(commands.commands[0].text == CommandText("claude"))
    }
}
