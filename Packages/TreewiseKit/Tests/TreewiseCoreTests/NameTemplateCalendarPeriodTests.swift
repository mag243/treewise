import Testing
import TreewiseCore

/// `{month}`, `{quarter}`, `{half}` and `{week}`: the period a file is about, from its date
/// (ADR 0207).
@Suite struct NameTemplateCalendarPeriodTests {
    private static let fields =
        [NameTemplate.Field(name: "date", kind: .date), .init(name: "text", kind: .text)]
        + NameTemplate.Field.suppliedByTreewise

    private static func template(_ text: String) throws -> NameTemplate {
        try NameTemplate.parse(text, fields: fields).get()
    }

    private static func problem(_ text: String) -> NameTemplate.Problem? {
        guard case .failure(let problem) = NameTemplate.parse(text, fields: fields) else {
            return nil
        }
        return problem
    }

    private static func date(_ year: Int, _ month: Int, _ day: Int) -> SuggestedDate {
        SuggestedDate(year: year, month: month, day: day, source: .insideFile)
    }

    /// The names made for a file of `date` in the folder `above[0]`, among `names`.
    private func made(
        _ text: String, on date: SuggestedDate? = date(2026, 1, 20), among names: [String] = [],
        yearBefore: [String] = [], in above: [String] = ["Tax"],
        values: [String: NameTemplate.Value] = [:]
    ) throws -> [NameProposal] {
        NameProposal.make(
            from: [values], template: try Self.template(text), moduleID: "patterns",
            folderName: above[0], foldersAbove: Array(above.dropFirst()), suggestedDate: date,
            folderNames: FolderNames(names), namesYearBefore: FolderNames(yearBefore),
            currentName: "scan.pdf")
    }

    // MARK: Moving

    @Test(arguments: [
        ("{year}.{month}", "2026.01"), ("{year}.{month:-1}", "2025.12"),
        ("{year}.{month:+1}", "2026.02"), ("{year}.{month:-13}", "2024.12"),
        ("{year}.Q{quarter}", "2026.Q1"), ("{year}.Q{quarter:-1}", "2025.Q4"),
        ("{year} H{half}", "2026 H1"), ("{year} H{half:-1}", "2025 H2"),
        ("{year} W{week}", "2026 W04"), ("{year} W{week:-4}", "2025 W52"),
        ("{month:-1} {year:yy}", "12 25"), ("{month:MMMM@en:-1} {year}", "December 2025"),
        ("{month:MM MMMM@nl}", "01 januari"), ("Rent {month:-1}", "Rent 12"),
    ])
    func aPeriodIsThatOfTheDateMovedWithItsYear(_ text: String, _ name: String) throws {
        #expect(try made(text).map(\.name) == [name])
    }

    @Test(arguments: [
        (date(2025, 12, 29), "2026 W01"), (date(2027, 1, 1), "2026 W53"),
        (date(2026, 12, 28), "2026 W53"),
    ])
    func aWeekHasTheYearOfItsWeek(_ day: SuggestedDate, _ name: String) throws {
        #expect(try made("{year} W{week}", on: day).first?.name == name)
    }

    @Test func thePartsOfAChoiceEachHaveTheirOwnPeriod() throws {
        let names = try made("<VAT {year}.Q{quarter:-1}|Payroll {year}.{month:-1}>").map(\.name)
        #expect(names == ["VAT 2025.Q4", "Payroll 2025.12"])
    }

    @Test func aPeriodDoesNotHangOnWhichFilesAreThereOrOnTheFoldersYear() throws {
        for folders in [["2025"], ["2026"]] {
            let names = try made(
                "Payroll {year}.{month:-1}", among: ["Payroll 2026.01.pdf"], in: folders)
            #expect(names.map(\.name) == ["Payroll 2025.12"])
        }
        let gap = try made(
            "Payroll {year}.{month:-1}", on: Self.date(2025, 4, 10),
            among: ["Payroll 2025.01.pdf"])
        #expect(gap.map(\.name) == ["Payroll 2025.03"])
        #expect(gap.first?.periodNote == nil, "a missing period is no reason for a mark")
    }

    // MARK: Which date

    /// A file of 3 February with an invoice of 20 January in it.
    private static let read: [String: NameTemplate.Value] = [
        "date": .date(year: 2026, month: 1, day: 20),
        "date:content": .date(year: 2026, month: 1, day: 20),
        "date:file": .date(year: 2026, month: 2, day: 3),
    ]

    @Test(arguments: [
        ("{date} Rent {month}", "2026-01-20 Rent 01"),
        ("{date:file} Rent {month}", "2026-02-03 Rent 02"),
        ("Rent {month} {date:content}", "Rent 01 2026-01-20"),
        ("Rent {year}.{month}", "Rent 2026.02"),
        ("{date} Rent {month:file}", "2026-01-20 Rent 02"),
        ("{date} Rent {year}.{month:file:-1}", "2026-01-20 Rent 2026.01"),
        ("Rent {month:content}", "Rent 01"),
        ("Rent {month:content:MMMM@en:-1} {year}", "Rent December 2025"),
        ("{date:file} {year} W{week:content}", "2026-02-03 2026 W04"),
        ("H{half:content} Q{quarter:file:-1}", "H1 Q4"),
        ("{date|text} Rent {month}", "2026-01-20 Rent 01"),
        ("Rent {month}[ {date:content}]", "Rent 01 2026-01-20"),
    ])
    func aPeriodIsThatOfTheDateInTheNameElseOfTheFileOrOfItsSource(
        _ text: String, _ name: String
    ) throws {
        let made = try made(text, on: Self.date(2026, 2, 3), values: Self.read)
        #expect(made.map(\.name) == [name])
    }

    /// Nothing was read in the document: what asks for its date stays open.
    @Test(arguments: [
        ("Rent {year}.{month:content}", "Rent ▮.▮"),
        ("{date:content} {text} {month}", "▮ Rent ▮"),
        ("{text} {month}[ {date:content}]", "Rent 02"),
        ("{date:content} {text} {month:file}", "▮ Rent 02"),
    ])
    func aPeriodOfADateThatIsNotThereIsAGap(_ text: String, _ name: String) throws {
        let made = try made(text, on: Self.date(2026, 2, 3), values: ["text": .text("Rent")])
        #expect(made.map(\.name) == [name])
    }

    @Test func onlyAPeriodOfTheFilesDateIsToBeChecked() throws {
        let source = { (text: String) in
            try made(text, on: Self.date(2026, 2, 3), values: Self.read).first?.dateSource
        }
        #expect(try source("Rent {month}") == .insideFile)
        #expect(try source("{date} Rent {month}") == nil)
        #expect(try source("Rent {month:content}") == nil)
        #expect(try source("{date} Rent {month:file}") == .insideFile)
    }

    @Test func withoutADateThePeriodIsAGap() throws {
        let made = try made("Rent {year}.{month}", on: nil)
        #expect(made.map(\.name) == ["Rent ▮.▮"])
    }

    // MARK: A period that is there

    @Test func aPeriodThereAlreadyIsMarkedWithTheNextFreeOneSecond() throws {
        let made = try made(
            "Payroll {year}.{month:-1}",
            among: ["Payroll 2025.12.pdf", "Payroll 2026.01.pdf"])
        #expect(made.map(\.name) == ["Payroll 2025.12", "Payroll 2026.02"])
        #expect(made.map(\.periodNote) == [.alreadyThere("month"), nil])
    }

    // MARK: Counting on

    @Test(arguments: [
        (["2025.09.pdf", "2025.10.pdf"], [], "2025.11"), (["2025.12.pdf"], [], "2026.01"),
        ([], ["2025.10.pdf", "2025.11.pdf"], "2025.12"), ([], ["2025.12.pdf"], "2026.01"),
        (["2026.02.pdf"], ["2025.12.pdf"], "2026.03"),
    ])
    func nextGoesOnFromTheLastPeriodHereElseAYearBefore(
        _ names: [String], _ before: [String], _ name: String
    ) throws {
        let made = try made(
            "{year}.{month:next}", on: Self.date(2026, 6, 1), among: names, yearBefore: before,
            in: ["2026"])
        #expect(made.map(\.name) == [name])
        #expect(made.first?.periodNote == nil)
        #expect(made.first?.dateSource == nil, "the date has no part in it")
    }

    @Test func nextWithoutAPeriodToGoOnFromStartsAtTheDateToBeChecked() throws {
        let made = try made("{year}.{month:next}")
        #expect(made.map(\.name) == ["2026.01"])
        #expect(made.first?.periodNote == .startedFromDate("month"))
    }

    @Test func nextReadsMonthNamesAndWeeksOverTheYearsEnd() throws {
        #expect(
            try made("{month:MMMM@nl:next} {year}", among: ["december 2025.pdf"]).first?.name
                == "januari 2026")
        #expect(try made("{year} W{week:next}", among: ["2025 W52.pdf"]).first?.name == "2026 W01")
        #expect(try made("{year} W{week:next}", among: ["2026 W52.pdf"]).first?.name == "2026 W53")
    }

    @Test func theNamesAYearBeforeFitWithTheirOwnFoldersNames() throws {
        let made = try made(
            "{folder} {year}.{month:next}", yearBefore: ["2025 2025.11.pdf"], in: ["2026"])
        #expect(made.first?.name == "2026 2025.12")
    }

    // MARK: A year on its own

    @Test func aYearOnItsOwnIsThatOfTheFolderElseOfTheDate() throws {
        #expect(try made("Statement {year}", in: ["Bank", "2024"]).first?.name == "Statement 2024")
        #expect(try made("Statement {year}", in: ["2024"]).first?.dateSource == nil)
        let fromDate = try made("Statement {year}")
        #expect(fromDate.first?.name == "Statement 2026")
        #expect(fromDate.first?.dateSource == .insideFile)
        #expect(try made("{year:-1}", in: ["2026"]).first?.name == "2025")
        #expect(try made("{year:yy:+1}", in: ["2026"]).first?.name == "27")
    }

    @Test func aSeriesWithoutNamesStartsInTheFoldersYear() throws {
        #expect(try made("{year}-{seq:001-}", in: ["2024"]).first?.name == "2024-001")
    }

    // MARK: What a pattern may hold

    @Test(arguments: [
        ("{year:-1}.{month}", NameTemplate.Problem.movedYear(move: "-1", besidePeriod: "month")),
        (
            "{year:yy:+2} {month:content:MMMM}",
            NameTemplate.Problem.movedYear(move: "+2", besidePeriod: "month:content")
        ),
        (
            "<{year:-1}|{year:-1} Q{quarter}>",
            NameTemplate.Problem.movedYear(move: "-1", besidePeriod: "quarter")
        ),
        ("{month:-1} [paid] {year:+1}", NameTemplate.Problem.movedYearBeside("month:-1")),
        ("{year:-1}.{seq:12}", NameTemplate.Problem.movedYearBeside("seq")),
    ])
    func aYearBesideAPeriodIsNotMovedItself(_ text: String, _ problem: NameTemplate.Problem) {
        #expect(Self.problem(text) == problem)
    }

    @Test(arguments: [
        "{month:0}", "{month:-0}", "{month:1}", "{month:yyyy}", "{month:MM:next:next}",
        "{quarter:MM}", "{week:Next}", "{month:}", "{month:-1:content}", "{quarter:content:MM}",
    ])
    func refusesWhatNoPeriodTakes(_ text: String) {
        let period = String(text.dropFirst().prefix { $0 != ":" })
        #expect(Self.problem(text + " a") == .invalidPeriodFormat(period))
    }

    @Test(arguments: ["{year:next}", "{year:content:-1}", "{seq:-1}", "{seq:content}"])
    func refusesAPeriodsFormsOnAnotherField(_ text: String) {
        #expect(Self.problem(text + " a") == .invalidFormat)
    }

    @Test func aMovedYearMayStandInAnotherPartThanAPeriod() {
        #expect(Self.problem("<Statement {year:-1}|{year}.{month}>") == nil)
    }

    // MARK: Recognizing

    @Test(arguments: [
        ("{year}.{month:-1}", "2025.12", true), ("{year}.{month}", "2025.13", false),
        ("Q{quarter}", "Q4", true), ("Q{quarter}", "Q5", false), ("H{half}", "H3", false),
        ("W{week}", "W53", true), ("W{week}", "W54", false),
        ("{month:MMMM:next}", "maart", true), ("{month:MMMM}", "03", false),
    ])
    func recognizesOnlyWhatIsAPeriod(_ text: String, _ name: String, _ fits: Bool) throws {
        #expect(try Self.template(text).matches(name) == fits)
    }
}
