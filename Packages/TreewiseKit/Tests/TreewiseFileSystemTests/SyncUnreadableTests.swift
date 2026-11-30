import Foundation
import Testing
import TreewiseCore
import TreewiseTestSupport

@testable import TreewiseFileSystem

/// Another device's sync file that cannot be read is told, so the user learns why its
/// changes do not arrive (ADR 0144).
@Suite struct SyncUnreadableTests {
    private func damage(_ device: String, in drive: TempDirectory) throws {
        try Data("{ not json".utf8).write(
            to: drive.url.appending(path: ".treewise.settings/devices/\(device).json"))
    }

    @Test func anotherDevicesFileThatCannotBeReadIsTold() async throws {
        let pair = try SyncTestPair.make()
        let (mac, other, drive) = (pair.mac, pair.ipad, pair.drive)
        _ = await other.session.start(drives: [drive.url], patterns: nil, commands: nil)
        _ = await mac.session.start(drives: [drive.url], patterns: nil, commands: nil)
        #expect(await mac.session.unreadableDevices().isEmpty)

        try damage("b-ipad", in: drive)
        await mac.session.refresh()

        #expect(await mac.session.unreadableDevices() == ["b-ipad"], "by the name it had")
    }

    @Test func aFileOfADeviceNeverReadIsToldWithoutAName() async throws {
        let pair = try SyncTestPair.make()
        let (mac, drive) = (pair.mac, pair.drive)
        _ = await mac.session.start(drives: [drive.url], patterns: nil, commands: nil)
        try damage("c-mac", in: drive)

        await mac.session.refresh()

        #expect(await mac.session.unreadableDevices() == [nil])
    }

    @Test func itsOwnDamagedFileIsWrittenAgainAndNotTold() async throws {
        let pair = try SyncTestPair.make()
        let (mac, drive) = (pair.mac, pair.drive)
        _ = await mac.session.start(drives: [drive.url], patterns: nil, commands: nil)
        try damage("a-mac", in: drive)

        await mac.session.refresh()

        #expect(await mac.session.unreadableDevices().isEmpty)
    }

    @Test func aFileReadAgainIsNoLongerTold() async throws {
        let pair = try SyncTestPair.make()
        let (mac, other, drive) = (pair.mac, pair.ipad, pair.drive)
        _ = await other.session.start(drives: [drive.url], patterns: nil, commands: nil)
        _ = await mac.session.start(drives: [drive.url], patterns: nil, commands: nil)
        try damage("b-ipad", in: drive)
        await mac.session.refresh()

        other.clock.advance()
        var commands = CustomCommands()
        _ = commands.add(name: "Claude", command: "claude")
        await other.session.commandsChanged(from: CustomCommands(), to: commands)
        _ = await other.session.refresh()
        await mac.session.refresh()

        #expect(await mac.session.unreadableDevices().isEmpty)
    }
}
