#if os(macOS)
    import Darwin
    import Foundation
    import Testing
    import TreewiseCore
    import TreewiseTestSupport

    @testable import TreewiseFileSystem

    /// Removing the source of a move, and locks (ADR 0004, ADR 0018).
    @Suite struct FileCopierRemovingTests {
        private var manager: FileManager { .default }

        /// What was not foreseen: the source is protected as it is being removed.
        @Test func aSourceThatStopsPartwayIsWholeAgain() throws {
            let directory = try TempDirectory()
            try directory.makeFolder("Source/Private")
            for name in ["a", "b", "Private/c"] {
                try directory.makeFile("Source/" + name, contents: name)
            }
            let source = directory.url("Source")
            let old = Date(timeIntervalSince1970: 1_500_000_000)
            let state: [FileAttributeKey: Any] = [.posixPermissions: 0o700, .modificationDate: old]
            let folder = directory.url("Source/Private").path
            try manager.setAttributes(state, ofItemAtPath: folder)
            let copy = try FileCopier.copyCompletely(
                source, into: directory.url, as: "Copy", onFile: { _, _ in },
                control: TransferControl())
            try ItemProtection.protect(source)
            try ItemProtection.protectEntries(of: directory.url)
            defer { ItemProtection.clear(directory.url) }

            #expect(throws: (any Error).self) { try FileCopier.remove(source, copiedTo: copy) }

            #expect(
                try manager.subpathsOfDirectory(atPath: source.path).sorted() == [
                    "Private", "Private/c", "a", "b",
                ])
            let now = try manager.attributesOfItem(atPath: folder)
            #expect(now[.posixPermissions] as? Int == 0o700, "a private folder stays private")
            #expect(now[.modificationDate] as? Date == old)
        }

        /// A link may be locked itself; the file it leads to is another one.
        @Test func aLinksLockIsItsOwn() throws {
            let directory = try TempDirectory()
            let target = try directory.makeFile("target", contents: "t")
            try directory.makeSymlink("link", to: "target")
            let link = directory.url("link")
            FileCopier.lock(target)
            defer { FileCopier.unlock(target) }
            #expect(!FileCopier.isLocked(link))
            FileCopier.lock(link)
            #expect(FileCopier.isLocked(link))
            #expect(FileCopier.unlock(link))
            #expect(FileCopier.isLocked(target), "still locked")
        }
    }
#endif
