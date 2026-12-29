#if os(macOS)
    import Foundation
    import Testing
    import TreewiseCore
    import TreewiseFileSystem
    import TreewiseTestSupport

    /// Transfers on disk that must never cost the user a file, inside a TempDirectory with
    /// its own Trash.
    @Suite struct TransferSafetyTests: ArchiveTesting {
        private func text(_ directory: TempDirectory, _ path: String) -> String? {
            try? String(contentsOf: directory.url(path), encoding: .utf8)
        }

        @Test func replacesAFolderWithTheOneInsideAndUndoes() async throws {
            let directory = try TempDirectory()
            try directory.makeFolder("x/foo/foo")
            try directory.makeFile("x/foo/foo/inner.txt", contents: "inner")
            try directory.makeFile("x/foo/outer.txt", contents: "outer")
            let runner = runner(directory)

            let result = try await runner.transfer(
                [try await runner.item(at: id(directory, "x/foo/foo"))], to: id(directory, "x"),
                mode: .move, resolver: ScriptedResolver(.replace))
            #expect(try names(directory, in: "x") == ["foo"])
            #expect(try names(directory, in: "x/foo") == ["inner.txt"])

            try await runner.undo(result.undo)
            #expect(try names(directory, in: "x") == ["foo"])
            #expect(text(directory, "x/foo/outer.txt") == "outer")
            #expect(text(directory, "x/foo/foo/inner.txt") == "inner")
        }

        @Test func aCopyThatFailsLeavesTheFileItWouldReplace() async throws {
            let directory = try TempDirectory()
            try directory.makeFolder("from")
            try directory.makeFolder("to")
            try directory.makeFile("from/a.txt", contents: "new")
            try directory.makeFile("to/a.txt", contents: "old")
            let runner = runner(directory)
            let item = try await runner.item(at: id(directory, "from/a.txt"))
            try manager.setAttributes(
                [.posixPermissions: 0o000], ofItemAtPath: directory.url("from/a.txt").path)

            await #expect(throws: FileSystemError.self) {
                try await runner.transfer(
                    [item], to: id(directory, "to"), mode: .copy,
                    resolver: ScriptedResolver(.replace))
            }
            #expect(try names(directory, in: "to") == ["a.txt"])
            #expect(text(directory, "to/a.txt") == "old")
        }

        /// A file Locked in Finder's Get Info.
        private func lock(_ directory: TempDirectory, _ path: String, _ isLocked: Bool = true)
            throws
        {
            try manager.setAttributes(
                [.immutable: isLocked], ofItemAtPath: directory.url(path).path)
        }

        @Test func copiesALockedFileWhichStaysLocked() async throws {
            let directory = try TempDirectory()
            try directory.makeFolder("from")
            try directory.makeFolder("to")
            try directory.makeFile("from/a.txt", contents: "a")
            try lock(directory, "from/a.txt")
            defer {
                try? lock(directory, "from/a.txt", false)
                try? lock(directory, "to/a.txt", false)
            }
            let runner = runner(directory)

            try await runner.transfer(
                [try await runner.item(at: id(directory, "from/a.txt"))],
                to: id(directory, "to"), mode: .copy, resolver: ScriptedResolver())
            #expect(try names(directory, in: "to") == ["a.txt"])
            let copy = try manager.attributesOfItem(atPath: directory.url("to/a.txt").path)
            #expect(copy[.immutable] as? Bool == true)
        }

        @Test func aFailedCopyLeavesNothingOfItsLockedFiles() async throws {
            let directory = try TempDirectory()
            try directory.makeFolder("from/Project")
            try directory.makeFolder("to")
            try directory.makeFile("from/Project/a.txt", contents: "a")
            try directory.makeFile("from/Project/b.txt", contents: "b")
            try lock(directory, "from/Project/a.txt")
            defer { try? lock(directory, "from/Project/a.txt", false) }
            try manager.setAttributes(
                [.posixPermissions: 0o000], ofItemAtPath: directory.url("from/Project/b.txt").path)
            let runner = runner(directory)

            await #expect(throws: FileSystemError.self) {
                try await runner.transfer(
                    [try await runner.item(at: id(directory, "from/Project"))],
                    to: id(directory, "to"), mode: .copy, resolver: ScriptedResolver())
            }
            #expect(try names(directory, in: "to") == [])
        }

        /// By its path, and by a path through a link to it.
        @Test(arguments: ["x", "x/sub", "door/sub"], [TransferMode.copy, .move])
        func aFolderDoesNotGoIntoItself(_ target: String, _ mode: TransferMode) async throws {
            let directory = try TempDirectory()
            try directory.makeFolder("x/sub")
            try directory.makeFile("x/a.txt", contents: "a")
            try directory.makeSymlink("door", to: "x")
            let runner = runner(directory)
            let folder = try await runner.item(at: id(directory, "x"))

            await #expect(throws: FileSystemError.intoItself(folder.id)) {
                try await runner.transfer(
                    [folder], to: id(directory, target), mode: mode, resolver: ScriptedResolver())
            }
            #expect(try names(directory, in: "x") == ["a.txt", "sub"])
            #expect(try names(directory, in: "x/sub") == [])
        }

        /// A copy of a link goes anywhere, also into the folder the link leads to.
        @Test func aLinkIsCopiedIntoTheFolderItLeadsTo() async throws {
            let directory = try TempDirectory()
            try directory.makeFolder("x")
            try directory.makeSymlink("link", to: "x")
            let runner = runner(directory)
            try await runner.transfer(
                [try await runner.item(at: id(directory, "link"))], to: id(directory, "x"),
                mode: .copy, resolver: ScriptedResolver())
            #expect(try names(directory, in: "x") == ["link"])
        }

        @Test func changesTheArchiveALinkLeadsToAndUndoes() async throws {
            let directory = try TempDirectory()
            try makeArchive(directory, "Real.zip")
            try manager.createSymbolicLink(
                at: directory.url("Link.zip"), withDestinationURL: directory.url("Real.zip"))
            let before = try Data(contentsOf: directory.url("Real.zip"))
            let runner = runner(directory)

            let undo = try await runner.apply(
                .newFolder("One"), to: id(directory, "Link.zip"), onProgress: { _ in },
                control: TransferControl())
            #expect(try Data(contentsOf: directory.url("Real.zip")) != before)

            try await runner.undo(undo)
            #expect(try Data(contentsOf: directory.url("Real.zip")) == before)
            let link = try manager.destinationOfSymbolicLink(
                atPath: directory.url("Link.zip").path)
            #expect(link == directory.url("Real.zip").path)
        }
    }
#endif
