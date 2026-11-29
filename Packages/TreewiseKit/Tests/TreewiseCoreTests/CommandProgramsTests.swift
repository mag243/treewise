import Testing
import TreewiseCore

/// The programs a command starts, which Treewise checks are found on this Mac; a word it
/// cannot check without running part of the command is left out (ADR 0155).
@Suite struct CommandProgramsTests {
    @Test(arguments: [
        ("claude", ["claude"]),
        ("claude --continue", ["claude"]),
        ("cd {repo:path} && claude", ["cd", "claude"]),
        ("A=1 B=two npm run dev", ["npm"]),
        ("git pull | less", ["git", "less"]),
        ("make; make test || say failed", ["make", "say"]),
        ("code . && exit", ["code", "exit"]),
        ("zip -r {folder}.zip {selection}", ["zip"]),
        ("'my tool' --flag", ["my tool"]),
        ("\"lazy\"git", ["lazygit"]),
        ("/opt/homebrew/bin/lazygit", ["/opt/homebrew/bin/lazygit"]),
        ("sleep 1 & say done", ["sleep", "say"]),
        ("(cd docs; ls)", ["cd", "ls"]),
        ("if true; then claude; fi", ["true", "claude"]),
        ("echo a\nls", ["echo", "ls"]),
        ("claude && claude -c", ["claude"]),
    ])
    func findsThePrograms(text: String, programs: [String]) {
        #expect(CommandText(text).programs == programs)
    }

    @Test(arguments: [
        ("{repo:path}/run.sh", [String]()),
        ("$EDITOR notes.md", []),
        ("${EDITOR:-vi} notes.md", []),
        ("$(which claude)", []),
        ("`which claude` -c", []),
        ("./run.sh && claude", ["claude"]),
        ("~/bin/tool", []),
        ("tool$(touch x)", []),
        ("-rf now", []),
    ])
    func leavesOutAWordItCannotCheckWithoutRunningIt(text: String, programs: [String]) {
        #expect(CommandText(text).programs == programs)
    }
}
