#if os(macOS)
    import Foundation
    import Testing
    import TreewiseCore
    import TreewiseFileSystem
    import TreewiseTestSupport

    /// Hearing a change deep below a folder (ADR 0185).
    @Suite struct FolderTreeWatcherTests {
        @Test(.timeLimit(.minutes(1))) func hearsAFileMadeInAFolderBelow() async throws {
            let root = try TempDirectory()
            let deep = try root.makeFolder("2025/Tax")
            let changes = FolderTreeWatcher().changes(below: FileItem.ID(root.path))
            let file = deep.appendingPathComponent("a.txt")
            try Data("a".utf8).write(to: file)
            var heard = false
            for await _ in changes {
                heard = true
                break
            }
            #expect(heard)
        }

        @Test func endsForAFolderThatIsNotThere() async {
            let changes = FolderTreeWatcher().changes(below: "/nowhere/at/all")
            var count = 0
            for await _ in changes { count += 1 }
            #expect(count == 0)
        }
    }
#endif
