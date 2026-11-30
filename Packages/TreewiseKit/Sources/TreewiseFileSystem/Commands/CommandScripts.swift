#if os(macOS)
    import Foundation
    import TreewiseCore

    /// Writes the small scripts a terminal opens to run a user's command (ADR 0155): each goes
    /// to the folder, shows the command as it will run, runs it in the user's login shell, interactive, and then starts
    /// that shell in the folder, so the window stays open. A script removes itself when it
    /// runs; they live in the user's temporary folder, which macOS clears of what is left.
    /// Terminal and iTerm run a `.command` file they are given to open, without Automation
    /// permission.
    public struct CommandScripts: Sendable {
        private static let scriptExtension = "command"
        /// Only the user may read, change or run a script.
        private static let permissions = 0o700
        /// Put before the command shown, as a prompt would be.
        private static let shownMark = "\u{25B8} "

        private let directory: URL
        private let shell: String

        /// The folder for the scripts in the user's temporary folder.
        public static var standardDirectory: URL {
            FileManager.default.temporaryDirectory.appending(path: "Treewise Commands")
        }

        /// Scripts in `directory`, which is made when needed, run in `shell`.
        public init(directory: URL = standardDirectory, shell: String = ProgramFinder.userShell) {
            self.directory = directory
            self.shell = shell
        }

        /// Writes a script that runs `command`, as filled in, in the folder at `folder`.
        ///
        /// - Throws: the file system's error when it cannot be written.
        public func write(_ command: String, in folder: String) throws -> URL {
            let fileManager = FileManager.default
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
            let url = directory.appending(path: UUID().uuidString)
                .appendingPathExtension(Self.scriptExtension)
            try Data(script(command, in: folder).utf8).write(to: url, options: .withoutOverwriting)
            try fileManager.setAttributes(
                [.posixPermissions: Self.permissions], ofItemAtPath: url.path)
            return url
        }

        /// The script's text. The command is shown as a quoted word, so nothing in it is
        /// expanded. The command and the shell kept open after it are one `-c` text
        /// on two lines, so a comment at the command's end does not swallow the shell.
        private func script(_ command: String, in folder: String) -> String {
            let shellWord = ShellQuote.word(shell)
            let inShell = command + "\nexec " + shellWord + " -l -i"
            return """
                #!/bin/sh
                rm -f -- "$0"
                cd -- \(ShellQuote.word(folder)) || exit 1
                printf '%s\\n' \(ShellQuote.word(Self.shownMark + command))
                exec \(shellWord) -l -i -c \(ShellQuote.word(inShell))

                """
        }
    }
#endif
