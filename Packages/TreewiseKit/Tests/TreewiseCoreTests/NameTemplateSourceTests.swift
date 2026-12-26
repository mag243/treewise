import Foundation
import Testing
import TreewiseCore

/// Where a field's value comes from, `:content` or `:file`, and the fields a document's
/// contents give, which every template knows (ADR 0159).
@Suite struct NameTemplateSourceTests {
    /// The free module's fields: what it fills, and what Treewise fills itself.
    private static let fields =
        [
            NameTemplate.Field(name: "date", kind: .date),
            NameTemplate.Field(name: "text", kind: .text),
        ]
        + NameTemplate.Field.suppliedByTreewise

    private static let fileDate = NameTemplate.Value.date(year: 2026, month: 3, day: 12)
    private static let documentDate = NameTemplate.Value.date(year: 2026, month: 2, day: 28)

    private func template(_ text: String) throws -> NameTemplate {
        try NameTemplate.parse(text, fields: Self.fields).get()
    }

    private func problem(_ text: String) -> NameTemplate.Problem? {
        if case .failure(let problem) = NameTemplate.parse(text, fields: Self.fields) {
            return problem
        }
        return nil
    }

    // MARK: - Reading

    @Test(arguments: [
        "{date:content}", "{date:file}", "{date:content:yyyy.MM.dd}", "{date:file:dd-MM-yy}",
        "{year:content}", "{year:content:yy}",
    ])
    func readsWhereAValueComesFrom(_ text: String) {
        #expect(problem(text) == nil, "\(text)")
    }

    @Test(arguments: ["{text:content}", "{date:content:xyz}", "{year:file}", "{folder:content}"])
    func refusesASourceAFieldDoesNotTake(_ text: String) {
        #expect(problem(text) == .invalidFormat, "\(text)")
    }

    // MARK: - Filling

    /// A module that declares `{year:content}` and `{date:content}` beside the plain fields
    /// still has `{year}` and `{date}` mean the plain ones: the written source decides.
    @Test func aFieldWithoutASourceHasNoneWhenTheModuleDeclaresASourcedOne() throws {
        let declared =
            [
                NameTemplate.Field(name: "date", kind: .date, source: .content),
                NameTemplate.Field(name: "year", kind: .year, source: .content),
            ] + Self.fields
        let template = try NameTemplate.parse("{year} {date}", fields: declared).get()
        let name = template.name(from: [
            "year": .text("2025"), "year:content": .text("2024"), "date": Self.fileDate,
            "date:content": Self.documentDate,
        ])
        #expect(name == "2025 2026-03-12")
    }

    /// `:c` and `:f` are written forms of `:content` and `:file` (ADR 0209).
    @Test(arguments: [
        ("{date:c}", "{date:content}"), ("{date:f}", "{date:file}"),
        ("{date:c:yyyy.MM.dd}", "{date:content:yyyy.MM.dd}"),
        ("{date:c:.}", "{date:content:yyyy.MM.dd}"), ("{year:c:yy}", "{year:content:yy}"),
        ("{month:f}", "{month:file}"), ("{month:c:MMMM:-1}", "{month:content:MMMM:-1}"),
        ("{week:c:next}", "{week:content:next}"),
    ])
    func aShortSourceIsTheLongOne(short: String, long: String) throws {
        let (short, long) = (try template(short), try template(long))
        #expect(short.fieldKeys == long.fieldKeys)
        let values = ["date": Self.fileDate, "date:file": Self.fileDate]
            .merging(["date:content": Self.documentDate, "year:content": .text("2025")]) { $1 }
        let context = NameTemplate.Context(
            siblingNames: [], currentName: "", fileYear: 2026,
            date: SuggestedDate(year: 2026, month: 3, day: 12, source: .fileSystem))
        let names = short.names(from: values, context: context).map(\.name)
        #expect(names == long.names(from: values, context: context).map(\.name))
        #expect(!names.isEmpty)
    }

    @Test(arguments: ["{text:c}", "{year:f}", "{folder:c}", "{date:c:xyz}", "{date:x}"])
    func refusesAShortSourceAFieldDoesNotTake(_ text: String) {
        #expect(problem(text) == .invalidFormat, "\(text)")
    }

    /// One separator is year, month and day with it between them (ADR 0209).
    @Test(arguments: [
        ("{date:.}", "2026.03.12"), ("{date:_}", "2026_03_12"), ("{date:-}", "2026-03-12"),
        ("{date:f:.}", "2026.03.12"),
    ])
    func aSeparatorAloneIsADatesFormat(_ text: String, name: String) throws {
        let pattern = try template(text)
        #expect(pattern.name(from: ["date": Self.fileDate, "date:file": Self.fileDate]) == name)
        #expect(pattern.matches(name))
    }

    @Test(arguments: ["{date: }", "{date:..}", "{date:.@nl}", "{month:.}", "{year:.}"])
    func refusesWhatIsNoSeparatorAlone(_ text: String) {
        #expect(problem(text) != nil, "\(text)")
    }

    @Test func aPlainDateIsTheDateTheModuleGives() throws {
        let values = ["date": Self.documentDate, "date:file": Self.fileDate]
        #expect(try template("{date:yyyy.MM.dd}").name(from: values) == "2026.02.28")
    }

    @Test func aDateFromTheContentIsOnlyTheContentsDate() throws {
        let values = ["date": Self.fileDate, "date:content": Self.documentDate]
        #expect(try template("{date:content:yyyy.MM.dd}").name(from: values) == "2026.02.28")
    }

    /// `:content` is a demand: without the content's date the place stays open, even when the
    /// module gives a date (ADR 0159).
    @Test func aDateFromTheContentLeavesAGapWithoutOne() throws {
        let values = ["date": Self.fileDate, "text": .text("Invoice")]
        #expect(try template("{date:content:yyyy.MM.dd} {text}").name(from: values) == "▮ Invoice")
    }

    @Test func aDateFromTheFileIsTheFilesDate() throws {
        let values = ["date": Self.documentDate, "date:file": Self.fileDate]
        #expect(try template("{date:file:yyyy.MM.dd}").name(from: values) == "2026.03.12")
    }

    @Test func aYearFromTheContentIsTheYearTheDocumentIsAbout() throws {
        let values: [String: NameTemplate.Value] = [
            "year:content": .text("2025"), "text": .text("VAT"),
        ]
        #expect(try template("{text} {year:content}").name(from: values) == "VAT 2025")
        #expect(try template("{text} {year:content:yy}").name(from: values) == "VAT 25")
    }

    // MARK: - Fields from a document's contents

    /// Every template knows them, so a pattern stays valid when the add-on that fills them
    /// is off (ADR 0159).
    @Test(arguments: [
        "{sender}", "{number}", "{subject}", "{kind}", "{year:content}.Q{quarter}",
        "{year:content}.{month}",
    ])
    func knowsTheFieldsOfADocumentsContents(_ text: String) {
        #expect(problem("{date} " + text) == nil, "\(text)")
    }

    @Test func aFieldOfTheContentsWithoutAValueLeavesAGap() throws {
        let values = ["date": Self.fileDate]
        #expect(
            try template("{date:yyyy.MM.dd} {sender} - {number}").name(from: values)
                == "2026.03.12 ▮ - ▮")
    }

    @Test func fillsTheFieldsOfTheContents() throws {
        let values: [String: NameTemplate.Value] = [
            "date": Self.documentDate, "sender": .text("Acme"), "number": .text("F26009"),
            "subject": .text("Cables"),
        ]
        #expect(
            try template("{date:yyyy.MM.dd} {sender} - {number} - {subject}").name(from: values)
                == "2026.02.28 Acme - F26009 - Cables")
    }

    /// A field nobody knows is still a mistake in the pattern (ADR 0159).
    @Test func aFieldNobodyKnowsIsAMistake() {
        #expect(problem("{date} {sendr}") == .unknownField("sendr"))
    }

    // MARK: - Recognizing

    @Test func recognizesANameWithFieldsFromTheContents() throws {
        let pattern = try template("{date:content:yyyy.MM.dd} {sender} - {number}")
        #expect(pattern.matches("2026.02.28 Acme - F26009"))
        #expect(!pattern.matches("Acme F26009"))
    }
}
