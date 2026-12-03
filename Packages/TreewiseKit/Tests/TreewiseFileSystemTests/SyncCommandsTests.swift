import Foundation
import Testing
import TreewiseCore
import TreewiseTestSupport

@testable import TreewiseFileSystem

/// The user's commands in sync between two devices (ADR 0144, ADR 0155), handed to the
/// other device's app as the saved patterns are.
@Suite struct SyncCommandsTests {
    private static func commands(_ names: String...) -> CustomCommands {
        var commands = CustomCommands()
        for name in names { _ = commands.add(name: name, command: name.lowercased()) }
        return commands
    }

    @Test func theCommandsChangedOnOneDeviceAreHandedToTheOthersApp() async throws {
        let pair = try SyncTestPair.make()
        let (mac, other, drive) = (pair.mac, pair.ipad, pair.drive)
        _ = await mac.session.start(drives: [drive.url], patterns: nil, commands: CustomCommands())
        let theirs = await other.session.start(
            drives: [drive.url], patterns: nil, commands: CustomCommands())
        #expect(theirs.isEmpty, "no commands on either: nothing to take over")

        let changed = Self.commands("Claude", "Lazygit")
        mac.clock.advance()
        await mac.session.commandsChanged(from: CustomCommands(), to: changed)

        #expect(await other.session.refresh() == [.customCommands(changed)])
    }

    @Test func aDamagedCommandFromAnotherDeviceKeepsTheOneThisDeviceHas() async throws {
        let pair = try SyncTestPair.make()
        let (mac, drive) = (pair.mac, pair.drive)
        let own = Self.commands("Claude", "Lazygit")
        _ = await mac.session.start(drives: [drive.url], patterns: nil, commands: own)
        let id = own.commands[1].id
        mac.clock.advance()
        try SyncFolder(driveRoot: drive.url, device: SyncDevice(id: "c-mac", name: "c-mac"))
            .write([
                SyncRecord(
                    key: SyncKey(.command(id), "command"), value: .number(7),
                    changedAt: mac.clock.now, device: "c-mac")
            ])

        let taken = await mac.session.refresh()

        #expect(taken == [.customCommands(own)], "the command stays as this device has it")
    }

    @Test func aDamagedPatternFromAnotherDeviceKeepsTheOneThisDeviceHas() async throws {
        let pair = try SyncTestPair.make()
        let (mac, drive) = (pair.mac, pair.drive)
        let examples = SavedPatterns.examples()
        _ = await mac.session.start(drives: [drive.url], patterns: examples, commands: nil)
        var own = examples
        _ = own.rename(examples.patterns[0].id, to: "Dated")
        mac.clock.advance()
        await mac.session.patternsChanged(from: examples, to: own)
        mac.clock.advance()
        try SyncFolder(driveRoot: drive.url, device: SyncDevice(id: "c-mac", name: "c-mac"))
            .write([
                SyncRecord(
                    key: SyncKey(.pattern(own.patterns[0].id), "name"), value: .bool(true),
                    changedAt: mac.clock.now, device: "c-mac")
            ])

        let taken = await mac.session.refresh()

        #expect(taken == [.savedPatterns(own)], "the pattern stays as this device has it")
    }

    @Test func aDevicesOwnCommandsFromBeforeSyncingAreHandedToTheOther() async throws {
        let pair = try SyncTestPair.make()
        let (mac, other, drive) = (pair.mac, pair.ipad, pair.drive)
        _ = await other.session.start(drives: [drive.url], patterns: nil, commands: nil)
        let own = Self.commands("Claude")

        _ = await mac.session.start(drives: [drive.url], patterns: nil, commands: own)

        #expect(await other.session.refresh() == [.customCommands(own)])
    }

    @Test func aCommandRemovedOnOneDeviceIsRemovedOnTheOther() async throws {
        let pair = try SyncTestPair.make()
        let (mac, other, drive) = (pair.mac, pair.ipad, pair.drive)
        let both = Self.commands("Claude", "Lazygit")
        _ = await mac.session.start(drives: [drive.url], patterns: nil, commands: both)
        _ = await other.session.start(drives: [drive.url], patterns: nil, commands: nil)
        await other.session.refresh()

        var fewer = both
        fewer.remove(both.commands[0].id)
        mac.clock.advance()
        await mac.session.commandsChanged(from: both, to: fewer)

        let taken = await other.session.refresh()
        #expect(taken == [.customCommands(fewer)])
        #expect(fewer.defaultCommand?.name == "Lazygit")
    }

    @Test func aCommandRemovedElsewhereStaysRemovedWhenADeviceStartsWithItsOldList()
        async throws
    {
        let pair = try SyncTestPair.make()
        let (mac, other, drive) = (pair.mac, pair.ipad, pair.drive)
        let both = Self.commands("Claude", "Lazygit")
        _ = await mac.session.start(drives: [drive.url], patterns: nil, commands: both)
        let first = await other.session.start(drives: [drive.url], patterns: nil, commands: nil)
        #expect(first == [.customCommands(both)])
        await other.session.stop()

        var fewer = both
        fewer.remove(both.commands[0].id)
        mac.clock.advance()
        await mac.session.commandsChanged(from: both, to: fewer)

        mac.clock.advance()
        let restarted = SyncTestDevice("b-ipad", support: other.support, clock: other.clock)
        let taken = await restarted.session.start(
            drives: [drive.url], patterns: nil, commands: both)
        let again = await restarted.session.refresh()
        #expect(taken == [.customCommands(fewer)], "what the others hold is taken over")
        #expect(again.isEmpty, "and the old list from before did not bring Claude back")
    }

    @Test func aDeviceWithoutCommandsRecordsNone() async throws {
        let pair = try SyncTestPair.make()
        let (mac, other, drive) = (pair.mac, pair.ipad, pair.drive)
        let own = Self.commands("Claude")
        _ = await mac.session.start(drives: [drive.url], patterns: nil, commands: own)
        _ = await other.session.start(drives: [drive.url], patterns: nil, commands: nil)
        _ = await other.session.refresh()

        mac.clock.advance()
        #expect(await mac.session.refresh().isEmpty, "the other device changed nothing")
    }
}

/// The Recognition list in sync between two devices (ADR 0144, ADR 0159).
extension SyncCommandsTests {
    @Test func theRecognitionListChangedOnOneDeviceIsHandedToTheOthersApp() async throws {
        let pair = try SyncTestPair.make()
        let (mac, other, drive) = (pair.mac, pair.ipad, pair.drive)
        _ = await mac.session.start(drives: [drive.url], patterns: nil)
        _ = await other.session.start(drives: [drive.url], patterns: nil)
        var changed = RecognitionList()
        changed.add("Fact.nr.", to: .number)
        mac.clock.advance()
        await mac.session.recognitionChanged(from: RecognitionList(), to: changed)

        #expect(await other.session.refresh() == [.recognition(changed)])
    }

    @Test func aDevicesOwnRecognitionListFromBeforeSyncingIsHandedToTheOther() async throws {
        let pair = try SyncTestPair.make()
        let (mac, other, drive) = (pair.mac, pair.ipad, pair.drive)
        _ = await other.session.start(drives: [drive.url], patterns: nil)
        var own = RecognitionList()
        own.addSender(inDocument: "Acme B.V.", inNames: "Acme")

        _ = await mac.session.start(drives: [drive.url], patterns: nil, recognition: own)

        #expect(await other.session.refresh() == [.recognition(own)])
    }
}
