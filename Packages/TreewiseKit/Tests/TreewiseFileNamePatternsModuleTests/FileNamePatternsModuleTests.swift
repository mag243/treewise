import Testing
import TreewiseCore
import TreewiseFileNamePatternsModule
import TreewiseModuleInterface

/// The file name patterns module fills in what it knows without reading contents (ADR 0057).
@Suite struct FileNamePatternsModuleTests {
    private let module = FileNamePatternsModule()

    private func request(
        _ name: String, date: SuggestedDate? = nil, siblings: [String] = [],
        folder: String = "Holiday 2026"
    ) -> NameRequest {
        NameRequest(
            id: "1", name: name, contentType: "public.data", byteCount: nil, created: nil,
            modified: nil, suggestedDate: date, siblingNames: siblings,
            folderName: folder)
    }

    private func values(_ request: NameRequest) async throws -> [String: NameTemplate.Value] {
        try #require(try await module.fieldValues(for: request).first)
    }

    /// Settings says what it does, in English, Dutch and German (ADR 0088).
    @Test func saysWhatItDoesInEnglishDutchAndGerman() {
        let module = FileNamePatternsModule()
        #expect(Set(module.description.summaries.keys) == ["en", "nl", "de"])
        #expect(module.description.summary(preferring: ["de-DE"])?.isEmpty == false)
    }

    /// What it finds in a folder's names, as Settings shows it (ADR 0088): every pattern in
    /// names, series and choices included (ADR 0159).
    @Test func saysWhatItRecognizes() {
        #expect(
            FileNamePatternsModule().description.recognizes == [
                "{date}", "{text}", "{folder}", "{year}", "{month}", "{month:-1}", "{quarter}",
                "{half}", "{week}", "{seq}", "{seq:2-24}", "{seq:2,4,6,8}", "{seq:+10}", "<…|…>",
            ])
    }

    /// It learns a series from the same folder a year before (ADR 0090, ADR 0159).
    @Test func readsTheYearBefore() {
        #expect(module.description.names.readsYearBefore)
    }

    /// A series by quarter, which only the advanced recognition found before (ADR 0159).
    @Test func recognizesASeriesByQuarter() {
        let names = [
            "Sales 2025.Q1.pdf", "Sales 2025.Q2.pdf", "Sales 2025.Q3.pdf", "Sales 2025.Q4.pdf",
        ]
        #expect(
            module.derivedTemplate(fromNames: names, folderName: "Sales")
                != TemplateDeriver.template(fromNames: names, folderName: "Sales"))
    }

    @Test func asksForNoContent() {
        #expect(module.description.names.neededContent.isEmpty)
    }

    @Test func isFree() {
        #expect(module.description.isFree)
    }

    @Test func handlesEveryItem() {
        #expect(module.description.names.contentTypes == ["public.item"])
    }

    @Test func itsDefaultTemplateParses() throws {
        #expect(throws: Never.self) {
            try NameTemplate.parse(
                module.description.names.defaultTemplate,
                fields: module.description.names.fields + [.folder]
            ).get()
        }
    }

    @Test func usesTheDateTheFileSuggests() async throws {
        let date = SuggestedDate(year: 2026, month: 11, day: 2, source: .insideFile)
        #expect(try await values(request("notes.txt", date: date))["date"] == date.value)
    }

    /// The file's date is also the value of `{date:file}` (ADR 0159).
    @Test func givesTheFilesDateForADateFromTheFile() async throws {
        let date = SuggestedDate(year: 2026, month: 11, day: 2, source: .fileSystem)
        #expect(try await values(request("notes.txt", date: date))["date:file"] == date.value)
    }

    /// It reads no contents, so it gives nothing for `{date:content}` (ADR 0159).
    @Test func givesNoDateFromTheContent() async throws {
        let date = SuggestedDate(year: 2026, month: 11, day: 2, source: .insideFile)
        #expect(try await values(request("notes.txt", date: date))["date:content"] == nil)
    }

    @Test func hasNoDateWithoutASuggestion() async throws {
        #expect(try await values(request("notes.txt"))["date"] == nil)
    }

    @Test(arguments: [
        ("notes.txt", "notes"), ("2026.11.02 Meeting notes.txt", "Meeting notes"),
        ("2026-11-02 - Meeting.txt", "Meeting"), ("Meeting_notes.txt", "Meeting notes"),
        ("a  b.txt", "a b"),
    ])
    func keepsTheMeaningfulPartOfTheName(_ name: String, _ text: String) async throws {
        #expect(try await values(request(name))["text"] == .text(text))
    }

    @Test(arguments: [
        "scan0041.pdf", "Scan 12.pdf", "IMG_2291.heic", "Document.pdf", "invoice(3).pdf",
        "Untitled.pdf", "Screenshot 2026-11-02.png", "document (2).pdf", "12345.pdf",
    ])
    func leavesTextEmptyWhenANameSaysNothing(_ name: String) async throws {
        #expect(try await values(request(name))["text"] == nil)
    }

    /// A number from the file is a field of modules that read files; the next number of
    /// a series is Treewise's `{seq}` (ADR 0067).
    @Test func fillsInTheDateAndTheTextOnly() {
        #expect(module.description.names.fields.map(\.name) == ["date", "text"])
    }

    @Test(arguments: [
        ("2026.08.14 - Holiday 2026 - c.heic", "c"),
        ("2026.08.14 - Holiday 202 - c.heic", "c"),
        ("2026.08.14 - holliday 2026 - c.heic", "c"),
        ("2026.08.14 Holiday - c.heic", "c"),
        ("Holiday 2026_c.heic", "c"),
        ("c - Holiday 2026.heic", "c"),
        ("2026.08.14 - Holiday 2025 - c.heic", "Holiday 2025 - c"),
        ("Holiday photos at the beach.heic", "Holiday photos at the beach"),
    ])
    func leavesTheFolderNameOutOfTheText(_ name: String, _ text: String) async throws {
        #expect(try await values(request(name))["text"] == .text(text))
    }

    @Test func hasNoTextWhenTheNameIsOnlyTheFolderName() async throws {
        #expect(try await values(request("2026.08.14 Holiday 2026.heic"))["text"] == nil)
    }

    @Test func derivesATemplateFromNames() {
        #expect(
            module.derivedTemplate(
                fromNames: ["Scan 1.pdf", "Scan 2.pdf", "Scan 3.pdf"], folderName: "Scans")
                == "Scan {seq}")
    }

    @Test func keepsAPeriodAfterTheTextInTheText() async throws {
        let text = try await values(
            request("2026.02.23 Tax Ofice - Payroll 2026.01.pdf", folder: "Taxes"))["text"]
        #expect(text == .text("Tax Ofice - Payroll 2026.01"))
    }

    /// A house's folder: most names start with a date, and a part of them, not all, end in
    /// its address, as do two without a date.
    private static let houseNames = [
        "2026.10.23 Oakfield Floors - Quote 5521v1 - Vinyl floor.pdf",
        "2026.10.14 Brightwire - Quote 77A - Extra wiring.pdf",
        "2026.09.08 Steelworks - Quote 00450012 - Doors and racks.pdf",
        "2026.06.25 Municipality - Permit decision.pdf",
        "2026.06.11 Green Survey - 26X1 - Nitrogen report Birch Road 9 Elmwood.pdf",
        "2026.04.28 Cable Notice - 26K0011-1 - Birch Road 9 Elmwood.pdf",
        "2026.03.30 Soil Lab - 2601 - Asbestos inventory Birch Road 9 Elmwood.pdf",
        "2026.03.26 Ground Tech - 2602 - Probe report Birch Road 9 Elmwood.pdf",
        "2025.11.05 Land Registry - Notice of change - Birch Road 9 Elmwood.pdf",
        "2025.07.31 Purchase agreement Birch Road 9 Elmwood.pdf",
        "Budget Birch Road 9 Elmwood.xlsx",
        "Building plan Birch Road 9 Elmwood.xlsx",
    ]

    /// The pattern most names follow wins, the simpler reading of a date at the start
    /// included (ADR 0067): the address that only some names end in does not.
    @Test func thePatternMostNamesFollowWinsADateAtTheStartToo() {
        let best = module.derivedTemplate(fromNames: Self.houseNames, folderName: "Elmwood")
        #expect(best == "{date:yyyy.MM.dd} {text}")
        let offered = module.derivedTemplates(
            fromNames: Self.houseNames, folderName: "Elmwood", licence: .none)
        #expect(offered.first == "{date:yyyy.MM.dd} {text}")
    }
}
