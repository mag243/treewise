import Testing
import TreewiseCore

/// Completing a keyword while typing a pattern (ADR 0156): which rows the list holds for
/// the text before the cursor, and what taking one writes. `|` in a text marks the cursor.
@Suite struct KeywordCompletionTests {
    private static let date = CompletionKeyword(
        name: "date", formats: [CompletionFormat("yyyy-MM-dd"), CompletionFormat("yyyy.MM.dd")])
    private static let keywords = [
        CompletionKeyword(name: "folder"), CompletionKeyword(name: "folder:path"),
        CompletionKeyword(name: "selection"), CompletionKeyword(name: "selection:path"), date,
    ]
    private static let quarter = CompletionKeyword(name: "quarter", letter: "Q")

    /// The text without its `|` and the cursor's place, in UTF-16 units as a field gives it.
    private static func split(_ marked: String) -> (String, Int) {
        let index = marked.firstIndex(of: "|") ?? marked.endIndex
        var text = marked
        if index < marked.endIndex { text.remove(at: index) }
        return (text, marked[..<index].utf16.count)
    }

    private static func rows(_ marked: String, _ keywords: [CompletionKeyword] = keywords)
        -> [String]?
    {
        let (text, cursor) = split(marked)
        return KeywordCompletion(text: text, cursor: cursor, keywords: keywords)?.rows.map(\.shown)
    }

    private static func taking(
        _ row: Int, in marked: String, _ keywords: [CompletionKeyword] = keywords
    ) -> String? {
        let (text, cursor) = split(marked)
        guard let completion = KeywordCompletion(text: text, cursor: cursor, keywords: keywords)
        else { return nil }
        let written = completion.writing(completion.rows[row], in: text)
        var result = written.text
        result.insert("|", at: String.Index(utf16Offset: written.cursor, in: result))
        return result
    }

    @Test(arguments: [
        (
            "cd {|",
            ["{folder}", "{folder:path}", "{selection}", "{selection:path}", "{date}", "{date:…}"]
        ),
        ("cd {f|", ["{folder}", "{folder:path}"]),
        ("cd {pa|", ["{folder:path}", "{selection:path}"]),
        ("cd {D|", ["{date}", "{date:…}"]),
        ("cd {folder:|", ["{folder:path}"]),
        ("{date:|", ["{date:yyyy-MM-dd}", "{date:yyyy.MM.dd}"]),
        ("{date:yyyy.|", ["{date:yyyy.MM.dd}"]),
    ])
    func listsTheRowsForTheTextBeforeTheCursor(marked: String, expected: [String]) {
        #expect(Self.rows(marked) == expected)
    }

    @Test(arguments: [
        "cd |", "cd {folder}|", "{x|", "{date:dd|", "{fo lder|", "awk '{print}'|", "{ |",
    ])
    func listsNothingOutsideAKeyword(marked: String) {
        #expect(Self.rows(marked) == nil)
    }

    @Test func takingAKeywordWritesItWithItsBrace() {
        #expect(Self.taking(1, in: "cd {fo|") == "cd {folder:path}|")
    }

    @Test func takingAKeywordWithFormatsAsItIsWritesItWithoutAFormat() {
        #expect(Self.taking(0, in: "{d|") == "{date}|")
    }

    @Test func takingTheRowToChooseAFormatWritesItsColon() {
        #expect(Self.taking(1, in: "{d| tax") == "{date:| tax")
    }

    @Test func takingAFormatWritesTheWholeKeyword() {
        #expect(Self.taking(1, in: "{date:y|") == "{date:yyyy.MM.dd}|")
    }

    @Test func takingAKeywordInsideOneReplacesItWhole() {
        #expect(Self.taking(0, in: "{sel|ection} done") == "{selection}| done")
    }

    @Test func aKeywordWithALetterIsWrittenWithIt() {
        #expect(Self.taking(0, in: "{q|", [Self.quarter]) == "Q{quarter}|")
    }

    @Test func aKeywordWithALetterAfterItsLetterIsWrittenOnce() {
        #expect(Self.taking(0, in: "Q{q|", [Self.quarter]) == "Q{quarter}|")
    }

    @Test func leavingTheFormatsKeepsTheKeywordAsItIs() {
        let (text, cursor) = Self.split("{date:yy| tax")
        let left = KeywordCompletion.leavingFormat(
            in: text, cursor: cursor, keywords: Self.keywords)
        #expect(left?.text == "{date} tax")
        #expect(left?.cursor == "{date}".utf16.count)
    }

    @Test func leavingWhereNoFormatIsChosenChangesNothing() {
        let (text, cursor) = Self.split("{dat|")
        #expect(
            KeywordCompletion.leavingFormat(in: text, cursor: cursor, keywords: Self.keywords)
                == nil)
    }

    @Test func leavingAKeywordWhoseColonIsItsOwnChangesNothing() {
        let (text, cursor) = Self.split("cd {folder:pa|")
        #expect(
            KeywordCompletion.leavingFormat(in: text, cursor: cursor, keywords: Self.keywords)
                == nil, "the list of keywords only closes")
    }

    @Test func aShellsDollarBraceListsNothingInACommand() {
        let (text, cursor) = Self.split("echo ${|")
        #expect(
            KeywordCompletion(text: text, cursor: cursor, keywords: Self.keywords, isShell: true)
                == nil)
        #expect(KeywordCompletion(text: text, cursor: cursor, keywords: Self.keywords) != nil)
    }

    @Test func aChoiceOfFieldsListsNothingAfterItsBar() {
        // `|` is the choice's own bar here, so the cursor is given as a number.
        #expect(KeywordCompletion(text: "{date|te", cursor: 8, keywords: Self.keywords) == nil)
    }

    @Test func takingAKeywordBeforeAChoicesBarKeepsTheChoice() throws {
        let completion = try #require(
            KeywordCompletion(text: "{dat|text}", cursor: 2, keywords: Self.keywords))
        let written = completion.writing(completion.rows[0], in: "{dat|text}")
        #expect(written.text == "{date|text}")
        #expect(written.cursor == "{date".utf16.count)
    }

    @Test func countsTheCursorInUTF16AsAFieldDoes() {
        #expect(Self.rows("😀 {f|") == ["{folder}", "{folder:path}"])
        #expect(Self.taking(0, in: "😀 {f|") == "😀 {folder}|")
    }
}

/// The formats the list offers after a keyword's colon, each with what it gives on a day
/// (ADR 0156).
@Suite struct CompletionFormatsTests {
    private static let day = FolderTemplateValues.Day(year: 2026, month: 11, day: 30)

    @Test func aDatesFormatsShowTheDay() {
        let formats = CompletionFormat.dates(on: Self.day, language: .english)
        #expect(formats.first?.format == "yyyy-MM-dd")
        #expect(formats.first?.example == "2026-11-30")
        #expect(formats.contains { $0.example == "November 2026" })
    }

    @Test func aMonthsFormatsWriteOnlyTheMonth() {
        #expect(
            CompletionFormat.months(on: Self.day, language: .english).map(\.example) == [
                "11 November", "11", "November",
            ])
    }

    @Test func aYearsFormatsShowTheYear() {
        #expect(CompletionFormat.years(on: Self.day).map(\.example) == ["26"])
    }

    @Test func aTextsFormatsAreItsCases() {
        #expect(
            CompletionFormat.cases(of: "tax return").map(\.example) == [
                "tax return", "TAX RETURN", "Tax Return",
            ])
        #expect(CompletionFormat.cases(of: "x").map(\.format) == ["lower", "upper", "title"])
    }

    @Test func offersARunningNumbersWidthsAndAStep() {
        #expect(CompletionFormat.series.map(\.format) == ["01-", "001-", "+10"])
        #expect(CompletionFormat.series.last?.example == "10, 20, 30")
    }

    @Test func everyFormatOfferedIsOneThePatternsRead() {
        for format in CompletionFormat.dates(on: Self.day, language: .english) {
            #expect(NameTemplate.problemInForm(of: "{date:\(format.format)}") == nil)
        }
        for format in CompletionFormat.series {
            #expect(NameTemplate.problemInForm(of: "{seq:\(format.format)}") == nil)
        }
    }
}

/// The short forms the list offers, and the long ones it follows when they are typed
/// (ADR 0209).
extension KeywordCompletionTests {
    // MARK: - Short and long forms (ADR 0209)

    private static let sources = [
        CompletionKeyword(
            name: "date",
            formats: [
                CompletionFormat("yyyy-MM-dd"), CompletionFormat(".", longForm: "yyyy.MM.dd"),
            ], sourcedNames: ["date:f", "date:file"]),
        CompletionKeyword(
            name: "date:c", longName: "date:content",
            formats: [
                CompletionFormat("yyyy-MM-dd"), CompletionFormat(".", longForm: "yyyy.MM.dd"),
            ]),
        CompletionKeyword(
            name: "month",
            formats: [
                CompletionFormat("-1"), CompletionFormat("f", longForm: "file"),
                CompletionFormat("c", longForm: "content"),
            ], sourcedNames: ["month:f", "month:file", "month:c", "month:content"]),
    ]

    @Test(arguments: [
        ("{date:|", ["{date:c}", "{date:c:…}", "{date:yyyy-MM-dd}", "{date:.}"]),
        ("{date:c|", ["{date:c}", "{date:c:…}"]),
        ("{date:con|", ["{date:content}", "{date:content:…}"]),
        ("{date:content|", ["{date:content}", "{date:content:…}"]),
        ("{date:yyyy.|", ["{date:yyyy.MM.dd}"]),
        ("{month:fi|", ["{month:file}"]), ("{month:c|", ["{month:c}"]),
    ])
    func offersTheShortFormAndFollowsTheLongOneTyped(marked: String, expected: [String]) {
        #expect(Self.rows(marked, Self.sources) == expected)
    }

    @Test(arguments: ["date:c", "date:content", "date:f", "date:file"])
    func aSourcesColonGivesTheDatesFormats(_ name: String) {
        #expect(
            Self.rows("{\(name):|", Self.sources) == ["{\(name):yyyy-MM-dd}", "{\(name):.}"])
    }

    @Test(arguments: ["month:c", "month:content", "month:f", "month:file"])
    func aPeriodsSourceIsFollowedByNoOtherSource(_ name: String) {
        #expect(Self.rows("{\(name):|", Self.sources) == ["{\(name):-1}"])
    }

    /// A keyword that takes no source, as a command's date, lists nothing after one.
    @Test func listsNothingAfterASourceAKeywordDoesNotTake() {
        #expect(Self.rows("{date:f:|") == nil)
    }

    @Test func leavingTheFormatsKeepsTheSourceAsTyped() {
        for name in ["date:c", "date:content", "date:f"] {
            let left = KeywordCompletion.leavingFormat(
                in: "{\(name):", cursor: name.count + 2, keywords: Self.sources)
            #expect(left?.text == "{\(name)}")
        }
    }
}
