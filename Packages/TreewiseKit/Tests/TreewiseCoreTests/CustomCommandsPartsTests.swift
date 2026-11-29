import Foundation
import Testing
import TreewiseCore

/// The commands as parts: each command an element, and the default (ADR 0144, ADR 0155).
@Suite struct CustomCommandsPartsTests {
    private func list() -> CustomCommands {
        var commands = CustomCommands()
        _ = commands.add(name: "Claude Code", command: "claude")
        _ = commands.add(name: "Images", command: "sips -Z 1600 {selection}")
        _ = commands.add(name: "Lazygit", command: "lazygit")
        let images = CommandScope(folders: false, folderNames: "*", files: true, fileNames: "*.png")
        commands.change(commands.commands[1].id, scope: images)
        return commands
    }

    @Test func readsBackFromItsParts() {
        var commands = list()
        commands.makeDefault(commands.commands[2].id)
        commands.move(fromOffsets: [0], toOffset: 3)
        #expect(CustomCommands(syncElements: commands.syncElements) == commands)
    }

    @Test func anEmptyListReadsBackEmpty() {
        let back = CustomCommands(syncElements: CustomCommands().syncElements)
        #expect(back.commands.isEmpty)
        #expect(back.defaultCommand == nil)
    }

    @Test func noElementsGiveAnEmptyList() {
        #expect(CustomCommands(syncElements: [:]) == CustomCommands())
    }

    @Test func aDefaultThatIsGoneFallsToTheFirst() {
        var elements = list().syncElements
        elements[.commandList] = ["default": .string("gone")]
        #expect(CustomCommands(syncElements: elements).defaultCommand?.name == "Claude Code")
    }

    @Test func twoDevicesChangingDifferentCommandsKeepBoth() {
        let base = list()
        var mac = base
        var other = base
        mac.change(base.commands[0].id, command: "claude --continue")
        other.change(base.commands[2].id, command: "lazygit --debug")
        var merged = base.syncElements
        for (element, parts) in mac.syncElements where parts != base.syncElements[element] {
            merged[element] = parts
        }
        for (element, parts) in other.syncElements where parts != base.syncElements[element] {
            merged[element] = parts
        }
        let commands = CustomCommands(syncElements: merged).commands
        #expect(
            commands.map(\.command) == [
                "claude --continue", "sips -Z 1600 {selection}", "lazygit --debug",
            ])
    }

    @Test func leavesOutTheSavedPatternsElements() {
        let commands = list()
        var elements = commands.syncElements
        elements[.pattern("p")] = ["name": .string("Tax"), "text": .string("{text}")]
        #expect(CustomCommands(syncElements: elements) == commands)
    }

    @Test func aCommandElementIsWrittenAndReadAsItsKind() throws {
        let element = SyncElement.command("c1")
        let data = try JSONEncoder().encode(element)
        #expect(try JSONDecoder().decode(SyncElement.self, from: data) == element)
        let list = try JSONEncoder().encode(SyncElement.commandList)
        #expect(try JSONDecoder().decode(SyncElement.self, from: list) == .commandList)
    }
}
