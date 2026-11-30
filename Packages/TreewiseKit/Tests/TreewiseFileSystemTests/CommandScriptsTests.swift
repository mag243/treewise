#if os(macOS)
    import Foundation
    import Testing
    import TreewiseTestSupport

    @testable import TreewiseFileSystem

    /// The small scripts a terminal opens to run a user's command in a folder (ADR 0155),
    /// run here with `/bin/sh` and a fake login shell in place of a terminal.
    @Suite struct CommandScriptsTests {
        private let folder: TempDirectory
        private let scripts: CommandScripts

        init() throws {
            folder = try TempDirectory()
            let shell = folder.url("fake-shell")
            // Runs what `-c` gives it; started without, as the shell kept open, it ends.
            try Data(
                "#!/bin/sh\nif [ \"$3\" = \"-c\" ]; then shift 3; eval \"$1\"; fi\nexit 0\n".utf8
            ).write(to: shell)
            try FileManager.default.setAttributes(
                [.posixPermissions: 0o755], ofItemAtPath: shell.path)
            scripts = CommandScripts(
                directory: try folder.makeFolder("Scripts"), shell: shell.path)
        }

        /// Runs `script` and returns what it wrote.
        @discardableResult
        private func run(_ script: URL) throws -> String {
            let process = Process()
            let output = Pipe()
            process.executableURL = URL(filePath: "/bin/sh")
            process.arguments = [script.path]
            process.standardOutput = output
            try process.run()
            let written = output.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            return String(bytes: written, encoding: .utf8) ?? ""
        }

        @Test func theScriptShowsTheCommandBeforeItsOutput() throws {
            let written = try run(try scripts.write("echo 'it ran'", in: folder.path))
            #expect(written == "▸ echo 'it ran'\nit ran\n")
        }

        @Test func theCommandIsShownAsWritten() throws {
            let written = try run(try scripts.write("echo \"$0\" > /dev/null", in: folder.path))
            #expect(written == "▸ echo \"$0\" > /dev/null\n", "nothing in it is expanded")
        }

        @Test func writesAScriptOnlyTheUserMayRun() throws {
            let script = try scripts.write("claude", in: folder.path)
            let attributes = try FileManager.default.attributesOfItem(atPath: script.path)
            #expect(attributes[.posixPermissions] as? Int == 0o700)
            #expect(script.pathExtension == "command")
        }

        @Test func theScriptRunsTheCommandInTheFolder() throws {
            let place = try folder.makeFolder("Ann's project; v2")
            let out = folder.url("out.txt")
            let script = try scripts.write("pwd > '\(out.path)'", in: place.path)
            try run(script)
            let written = try String(contentsOf: out, encoding: .utf8)
            #expect(written.trimmingCharacters(in: .newlines) == place.path)
        }

        @Test func theScriptRemovesItself() throws {
            let script = try scripts.write("true", in: folder.path)
            try run(script)
            #expect(!FileManager.default.fileExists(atPath: script.path))
        }

        @Test func aFolderThatIsGoneRunsNothing() throws {
            let out = folder.url("out.txt")
            let script = try scripts.write("touch '\(out.path)'", in: folder.url("gone").path)
            try run(script)
            #expect(!FileManager.default.fileExists(atPath: out.path))
        }
    }
#endif
