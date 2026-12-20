import Foundation
import Testing
import TreewiseCore

/// Which files of a watched folder get a proposal by themselves (ADR 0185).
@Suite struct WatchedFolderTests {
    private static let since = Date(timeIntervalSince1970: 1000)
    private let key = SmartFilingFile.Key(volume: "disk", file: 1)
    private var folder = WatchedFolder(path: "/Downloads", since: since)

    @Test func watchesOnlyFilesAddedSince() {
        #expect(folder.watches(key, added: Self.since.addingTimeInterval(1)))
        #expect(!folder.watches(key, added: Self.since.addingTimeInterval(-1)))
        #expect(!folder.watches(key, added: nil))
    }

    @Test mutating func watchesFilesThereWhenAsked() {
        folder.includesFilesThere = true
        #expect(folder.watches(key, added: Self.since.addingTimeInterval(-1)))
        #expect(folder.watches(key, added: nil))
    }

    @Test mutating func aFileDismissedIsLeftAlone() {
        folder.includesFilesThere = true
        folder.dismissed = [key]
        #expect(!folder.watches(key, added: Self.since.addingTimeInterval(1)))
    }
}
