import Testing
import TreewiseCore

/// The folders shown lately, for Go to Folder (ADR 0205).
@Suite struct RecentFoldersTests {
    private func id(_ name: String) -> FileItem.ID { FileItem.ID(name) }

    @Test func theLastFolderShownComesFirstAndOnlyOnce() {
        var recent = RecentFolders()
        for name in ["/a", "/b", "/a"] { recent.record(id(name)) }
        #expect(recent.folders == [id("/a"), id("/b")])
    }

    @Test func theOldestAreForgottenAboveTheLimit() {
        var recent = RecentFolders()
        for number in 0...RecentFolders.limit { recent.record(id("/\(number)")) }
        #expect(recent.folders.count == RecentFolders.limit)
        #expect(!recent.folders.contains(id("/0")))
        #expect(recent.folders.first == id("/\(RecentFolders.limit)"))
    }

    @Test func thisMacIsNoFolderToGoTo() {
        var recent = RecentFolders()
        recent.record(.computer)
        #expect(recent.folders.isEmpty)
    }

    @Test func whatWasKeptIsReadWithoutDuplicates() {
        #expect(
            RecentFolders(folders: [id("/a"), id("/b"), id("/a")]).folders == [id("/a"), id("/b")])
    }

    @Test func clearingLeavesNone() {
        var recent = RecentFolders(folders: [id("/a")])
        recent.clear()
        #expect(recent.folders.isEmpty)
    }
}
