import Foundation
import Testing
import TreewiseFileSystem
import TreewiseTestSupport

/// Copies of Treewise's own settings, made before a test version runs and put back as
/// Treewise quits when the user asks (ADR 0201).
@Suite struct SettingsBackupsTests {
    private let root: TempDirectory
    private let backups: SettingsBackups
    private var settings: URL { root.url("Treewise") }

    init() throws {
        root = try TempDirectory()
        backups = SettingsBackups(of: root.url("Treewise"), in: root.url("Backups"))
        try root.makeFolder("Treewise/Templates")
        try root.makeFile("Treewise/folder-settings.json", contents: "old")
        try root.makeFile("Treewise/Templates/year.json", contents: "template")
    }

    private func day(_ day: Int) -> Date { Date(timeIntervalSince1970: Double(day) * 86_400) }

    private func content(_ path: String) -> String? {
        try? String(contentsOf: root.url(path), encoding: .utf8)
    }

    @Test func copiesTheSettingsAndThePreferences() throws {
        let made = try backups.make(
            version: "1.7.0", preferences: ["rowDensity": "large"], now: day(1))
        #expect(backups.all().map(\.version) == ["1.7.0"])
        #expect(backups.all().map(\.date) == [day(1)])
        #expect(content("Treewise/folder-settings.json") == "old", "what is in use stays")
        #expect(made.version == "1.7.0")
    }

    @Test func keepsTheLastThree() throws {
        for number in 1...5 {
            try backups.make(version: "1.7.\(number)", preferences: [:], now: day(number))
        }
        #expect(backups.all().map(\.version) == ["1.7.5", "1.7.4", "1.7.3"], "newest first")
    }

    @Test func putsACopyBackOnlyWhenTold() throws {
        let made = try backups.make(
            version: "1.6.0", preferences: ["rowDensity": "large"], now: day(1))
        try root.makeFile("Treewise/folder-settings.json", contents: "new")
        try root.makeFile("Treewise/Templates/added.json", contents: "added")
        try backups.askToRestore(made)
        #expect(content("Treewise/folder-settings.json") == "new", "not while it is in use")

        let restored = try backups.restoreIfAsked(version: "1.7.0", preferences: [:], now: day(2))
        #expect(restored?["rowDensity"] as? String == "large")
        #expect(content("Treewise/folder-settings.json") == "old")
        #expect(content("Treewise/Templates/added.json") == nil, "nothing of the newer stays")
        #expect(content("Treewise/Templates/year.json") == "template")
        #expect(
            try backups.restoreIfAsked(version: "1.7.0", preferences: [:], now: day(3)) == nil,
            "it happens once")
    }

    /// Putting one back is itself no loss: what it replaces is copied first.
    @Test func whatIsReplacedIsCopiedToo() throws {
        let made = try backups.make(version: "1.6.0", preferences: [:], now: day(1))
        try root.makeFile("Treewise/folder-settings.json", contents: "new")
        try backups.askToRestore(made)
        _ = try backups.restoreIfAsked(version: "1.7.0", preferences: [:], now: day(2))
        #expect(backups.all().map(\.version) == ["1.7.0", "1.6.0"])
    }

    @Test func nothingIsPutBackUnasked() throws {
        try backups.make(version: "1.6.0", preferences: [:], now: day(1))
        #expect(try backups.restoreIfAsked(version: "1.7.0", preferences: [:], now: day(2)) == nil)
    }

    @Test func aMacWithoutSettingsYetHasACopyOfNone() throws {
        let empty = SettingsBackups(of: root.url("Nothing"), in: root.url("Others"))
        let made = try empty.make(version: "1.7.0", preferences: [:], now: day(1))
        try root.makeFolder("Nothing")
        try root.makeFile("Nothing/folder-settings.json", contents: "new")
        try empty.askToRestore(made)
        _ = try empty.restoreIfAsked(version: "1.7.0", preferences: [:], now: day(2))
        #expect(content("Nothing/folder-settings.json") == nil)
    }
}
