import Testing
import TreewiseCore

/// A command's keywords: read in the form of the name patterns, a problem typed, and
/// filled in quoted (ADR 0155).
@Suite struct CommandTextTests {
    private let tidepool = "/Users/you/Developer/tidepool"
    private let day = FolderTemplateValues.Day(year: 2026, month: 11, day: 29)

    private func values(
        folder: String? = nil, selection: [String] = [], repository: String? = nil
    ) -> CommandValues {
        CommandValues(
            folder: folder ?? tidepool, selection: selection, repository: repository, day: day,
            language: .english)
    }

    private func filled(_ text: String, _ values: CommandValues) -> String? {
        CommandText(text).filled(with: values)
    }

    // MARK: Reading

    @Test(arguments: [
        "claude", "{folder}", "{folder:path}", "{selection}", "{selection:path}", "{repo}",
        "{repo:path}", "{date}", "{date:yyyy-MM-dd}", "{date:d MMMM yyyy}", "{year}",
        "{year:yy}",
    ])
    func readsAKnownKeywordWithoutAProblem(text: String) {
        #expect(CommandText(text).problem == nil)
    }

    @Test(arguments: [("{name}", "{name}"), ("zip {folder}.zip {items}", "{items}")])
    func anUnknownKeywordIsAProblem(text: String, written: String) {
        #expect(CommandText(text).problem == .unknownKeyword(written))
    }

    @Test(arguments: [
        ("{folder:2}", "{folder:2}"), ("{date:HH:mm}", "{date:HH:mm}"),
        ("{year:yyyy}", "{year:yyyy}"), ("{selection:names}", "{selection:names}"),
    ])
    func aFormatAKeywordDoesNotTakeIsAProblem(text: String, written: String) {
        #expect(CommandText(text).problem == .invalidFormat(written))
    }

    @Test(arguments: [
        ("echo '{folder}'", "{folder}"), ("claude -n \"{folder} {date}\"", "{folder}"),
    ])
    func aKeywordInsideTheUsersOwnQuotesIsAProblem(text: String, written: String) {
        #expect(CommandText(text).problem == .keywordInQuotes(written))
    }

    @Test func aQuoteLeftOpenIsAProblem() {
        #expect(CommandText("echo 'nothing ends").problem == .unclosedQuote)
    }

    @Test(arguments: [
        "echo ${HOME}", "cp file.{txt,md} /tmp", "find . -name x -exec rm {} \\;",
        "awk '{print}' notes.txt", "awk '{print $1}' notes.txt", "echo \"{word}\"",
        "echo \\{folder\\}", "echo it\\'s",
    ])
    func bracesTheShellUsesStayText(text: String) {
        let command = CommandText(text)
        #expect(command.problem == nil)
        #expect(command.marks.isEmpty)
        #expect(command.filled(with: values()) == text)
    }

    @Test func marksEachKeywordWithItsKind() {
        let command = CommandText("cd {repo:path} && zip {folder}-{date}.zip {selection}")
        #expect(command.marks.map(\.kind) == [.repository, .folder, .date, .selection])
        #expect(
            command.marks.map { String(command.text[$0.range]) } == [
                "{repo:path}", "{folder}", "{date}", "{selection}",
            ])
    }

    @Test func marksAnUnknownKeywordAsAProblem() {
        let command = CommandText("echo {name} {folder}")
        #expect(command.marks.map(\.kind) == [.problem, .folder])
    }

    @Test func tellsWhetherItTakesTheSelectionOrTheRepository() {
        #expect(CommandText("du -sh {selection:path}").usesSelection)
        #expect(!CommandText("du -sh {selection:path}").usesRepository)
        #expect(CommandText("cd {repo} && claude").usesRepository)
        #expect(!CommandText("claude").usesSelection)
    }

    // MARK: Filling in

    @Test func fillsInTheFolderByNameAndByPath() {
        #expect(filled("echo {folder} {folder:path}", values()) == "echo tidepool \(tidepool)")
    }

    @Test func fillsInTheSelectionsNamesEachQuoted() {
        let selection = ["\(tidepool)/docs/Ann's notes.md", "\(tidepool)/docs/mock-up.png"]
        #expect(
            filled("zip -r docs.zip {selection}", values(selection: selection))
                == "zip -r docs.zip 'Ann'\\''s notes.md' mock-up.png")
    }

    @Test func fillsInTheSelectionsPaths() {
        let selection = ["\(tidepool)/two words.txt"]
        #expect(
            filled("open {selection:path}", values(selection: selection))
                == "open '\(tidepool)/two words.txt'")
    }

    @Test func aSelectedNameStartingWithADashIsWrittenAsInThisFolder() {
        let selection = ["\(tidepool)/-rf", "\(tidepool)/--help.txt"]
        #expect(filled("ls {selection}", values(selection: selection)) == "ls ./-rf ./--help.txt")
    }

    @Test func fillsInTheRepositoryByNameAndByPath() {
        #expect(
            filled("cd {repo:path} && echo {repo}", values(repository: tidepool))
                == "cd \(tidepool) && echo tidepool")
    }

    @Test func fillsInTheDayAndTheYearInTheNamePatternsFormats() {
        #expect(filled("echo {date}", values()) == "echo 2026-11-29")
        #expect(filled("echo {date:yyyy.MM.dd}", values()) == "echo 2026.11.29")
        #expect(filled("echo {date:.}", values()) == "echo 2026.11.29")
        #expect(filled("echo {date:d MMMM yyyy}", values()) == "echo '29 November 2026'")
        #expect(filled("echo {year} {year:yy}", values()) == "echo 2026 26")
    }

    @Test func textNextToAKeywordStaysPartOfTheWord() {
        #expect(
            filled("zip -r {folder}-{date}.zip .", values(folder: "/tmp/my project"))
                == "zip -r 'my project'-2026-11-29.zip .")
    }

    @Test func anAwkwardFolderNameStaysOneWord() {
        #expect(
            filled("echo {folder}", values(folder: "/tmp/$(touch x); echo `id`"))
                == "echo '$(touch x); echo `id`'")
    }

    @Test func isNotFilledInWithoutASelectionItTakes() {
        #expect(filled("du -sh {selection}", values()) == nil)
    }

    @Test func isNotFilledInOutsideARepositoryItTakes() {
        #expect(filled("cd {repo:path}", values()) == nil)
    }

    @Test func isNotFilledInWithAProblem() {
        #expect(filled("echo {name}", values()) == nil)
    }
}
