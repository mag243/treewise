import Testing
import TreewiseCore
import TreewiseUI

/// The user's commands in the settings (ADR 0155): kept, empty at first, and their changes
/// told to the sync, but not those it brings (ADR 0144).
@MainActor
@Suite struct BrowserSettingsCommandsTests {
    @Test func startsWithoutCommands() {
        let settings = BrowserSettings(store: MemorySettingsStore())
        #expect(settings.customCommands == CustomCommands())
    }

    @Test func keepsTheCommandsAndTheDefault() {
        let store = MemorySettingsStore()
        let settings = BrowserSettings(store: store)
        _ = settings.customCommands.add(name: "Claude Code", command: "claude")
        _ = settings.customCommands.add(name: "Lazygit", command: "lazygit")
        settings.customCommands.makeDefault(settings.customCommands.commands[1].id)

        let again = BrowserSettings(store: store).customCommands
        #expect(again == settings.customCommands)
        #expect(again.defaultCommand?.name == "Lazygit")
    }

    @Test func aChangeToTheCommandsIsToldWithWhatTheyWere() {
        let settings = BrowserSettings(store: MemorySettingsStore())
        var told: [(CustomCommands, CustomCommands)] = []
        settings.customCommandsChanged = { told.append(($0, $1)) }
        _ = settings.customCommands.add(name: "Claude Code", command: "claude")
        #expect(told.count == 1)
        #expect(told.first?.0 == CustomCommands())
        #expect(told.first?.1 == settings.customCommands)
    }

    @Test func commandsTakenOverFromAnotherDeviceAreNotToldButKept() {
        let store = MemorySettingsStore()
        let settings = BrowserSettings(store: store)
        var told = 0
        settings.customCommandsChanged = { _, _ in told += 1 }
        var theirs = CustomCommands()
        _ = theirs.add(name: "Claude Code", command: "claude")

        settings.takeOver(theirs)

        #expect(told == 0)
        #expect(BrowserSettings(store: store).customCommands == theirs)
    }
}
