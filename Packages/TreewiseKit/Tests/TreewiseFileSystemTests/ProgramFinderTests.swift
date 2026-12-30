#if os(macOS)
    import Foundation
    import Testing
    import TreewiseTestSupport

    @testable import TreewiseFileSystem

    /// Asking the user's shell which programs it finds (ADR 0155), with a fake shell in a
    /// `TempDirectory` in place of the user's login shell.
    @Suite struct ProgramFinderTests {
        private let folder: TempDirectory
        private let bin: URL

        init() throws {
            folder = try TempDirectory()
            bin = try folder.makeFolder("bin")
            for program in ["claude", "lazygit"] {
                try makeExecutable(bin.appending(path: program), "#!/bin/sh\nexit 0\n")
            }
        }

        private func makeExecutable(_ url: URL, _ text: String) throws {
            try Data(text.utf8).write(to: url)
            try FileManager.default.setAttributes(
                [.posixPermissions: 0o755], ofItemAtPath: url.path)
        }

        /// A shell that says something first, as a `.zshrc` may, then runs what `-c` gives
        /// it with the fake programs first on its PATH.
        private func shell(before: String = "echo 'Welcome back'") throws -> String {
            let url = folder.url("fake-shell")
            try makeExecutable(
                url,
                "#!/bin/sh\n\(before)\nPATH='\(bin.path):/usr/bin:/bin'\nexport PATH\nshift 3\neval \"$1\"\n"
            )
            return url.path
        }

        @Test func findsTheProgramsTheShellFinds() async throws {
            let finder = ProgramFinder(shell: try shell())
            let found = await finder.found(["claude", "lazygit", "nowhere", "cd"])
            #expect(found == ["claude", "lazygit", "cd"])
        }

        @Test func asksNothingForNoPrograms() async throws {
            let finder = ProgramFinder(shell: folder.url("no-shell").path)
            #expect(await finder.found([]) == [])
        }

        @Test func aShellThatFailsAnswersNothing() async throws {
            let finder = ProgramFinder(shell: try shell(before: "exit 1"))
            #expect(await finder.found(["claude"]) == nil)
        }

        @Test func aShellThatIsNotThereAnswersNothing() async throws {
            let finder = ProgramFinder(shell: folder.url("no-shell").path)
            #expect(await finder.found(["claude"]) == nil)
        }

        /// The shell never answers by itself, however long the test waits its turn on a busy
        /// machine; `exec` leaves no sleep behind once it is stopped.
        @Test func aShellThatHangsIsStoppedAndAnswersNothing() async throws {
            let finder = ProgramFinder(
                shell: try shell(before: "exec sleep 600"), timeout: .milliseconds(300))
            #expect(await finder.found(["claude"]) == nil)
        }

        @Test func aProgramsNameIsNeverRun() async throws {
            let finder = ProgramFinder(shell: try shell())
            let trap = folder.url("ran")
            let found = await finder.found(["x'; touch '\(trap.path)'; '", "$(touch \(trap.path))"])
            #expect(found == [])
            #expect(!FileManager.default.fileExists(atPath: trap.path))
        }
    }
#endif
