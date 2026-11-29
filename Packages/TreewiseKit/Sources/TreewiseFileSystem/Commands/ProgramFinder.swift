#if os(macOS)
    import Foundation
    import Synchronization
    import TreewiseCore

    /// Asks the user's own shell which programs it finds, so a command whose tool is not
    /// installed on this Mac is not offered (ADR 0155). The shell starts as a login shell and
    /// interactive, so it reads the user's `.zprofile` and `.zshrc` with their PATH, aliases
    /// and functions, as a terminal window's shell does.
    ///
    /// Each program is passed to `command -v` quoted, so no part of it runs; what the shell
    /// writes before Treewise's mark, as a `.zshrc` may, is left out. The shell gets no input
    /// and `timeout` to answer.
    public struct ProgramFinder: Sendable {
        /// The shell a user without `SHELL` set gets on macOS.
        private static let fallbackShell = "/bin/zsh"
        /// The line before the answers, and the one after them.
        private static let mark = "treewise-programs-3f9c1d"
        private static let endMark = mark + "-end"
        private static let foundWord = "found"
        /// How long the shell has by default: a `.zshrc` can take a moment.
        public static let standardTimeout = Duration.seconds(5)

        private let shell: String
        private let timeout: Duration

        /// A finder asking `shell`, by default the user's login shell.
        public init(shell: String = ProgramFinder.userShell, timeout: Duration = standardTimeout) {
            self.shell = shell
            self.timeout = timeout
        }

        /// The user's login shell, as `SHELL` names it, else zsh.
        public static var userShell: String {
            let named = ProcessInfo.processInfo.environment["SHELL"] ?? ""
            return named.isEmpty ? fallbackShell : named
        }

        /// The programs of `programs` the shell finds; nil when it did not answer, as when it
        /// failed or took too long.
        public func found(_ programs: [String]) async -> Set<String>? {
            guard !programs.isEmpty else { return [] }
            guard
                let output = await ShellRun(shell: shell, timeout: timeout).output(
                    of: script(programs))
            else { return nil }
            return Self.read(output, programs)
        }

        private func script(_ programs: [String]) -> String {
            var lines = ["printf '\\n%s\\n' \(Self.mark)"]
            for (index, program) in programs.enumerated() {
                lines.append(
                    "command -v \(ShellQuote.word(program)) >/dev/null 2>&1"
                        + " && printf '%s %d\\n' \(Self.foundWord) \(index)")
            }
            lines.append("printf '%s\\n' \(Self.endMark)")
            return lines.joined(separator: "\n")
        }

        /// The programs the answers between the marks name; nil without both marks.
        private static func read(_ output: String, _ programs: [String]) -> Set<String>? {
            let lines = output.split(separator: "\n", omittingEmptySubsequences: true)
            guard let start = lines.lastIndex(of: Substring(mark)),
                let end = lines[start...].firstIndex(of: Substring(endMark))
            else { return nil }
            var found: Set<String> = []
            for line in lines[(start + 1)..<end] {
                let words = line.split(separator: " ")
                guard words.count == 2, words[0] == foundWord, let index = Int(words[1]),
                    programs.indices.contains(index)
                else { continue }
                found.insert(programs[index])
            }
            return found
        }
    }
#endif
