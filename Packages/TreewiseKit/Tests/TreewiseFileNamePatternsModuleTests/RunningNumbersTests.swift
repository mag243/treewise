import Testing
import TreewiseCore
import TreewiseModuleInterface

@testable import TreewiseFileNamePatternsModule

/// Which numbers are a series and which are numbers of another kind, as an invoice's
/// (ADR 0067).
@Suite struct RunningNumbersTests {
    @Test(arguments: [
        [1, 2, 3, 4], [41, 42, 43], [412, 413], [1, 2, 4, 7], [10, 20, 30], [10, 20, 40],
        [3, 1, 2], [5, 5, 6, 7], [1, 2, 3, 4, 5, 6, 7, 8, 9, 100],
        [101, 102, 103, 9001, 9002, 9003],
    ])
    func countsOnByAFixedStep(_ numbers: [Int]) {
        #expect(RunningNumbers.countOn(numbers))
    }

    @Test(arguments: [
        [1234, 1301, 1377], [4411, 5522], [10, 20], [1, 2, 3, 40], [3, 2025, 4471], [7], [],
        [1234, 1235, 1301, 1377], [1234, 1301, 1377, 1502, 1533, 1610],
    ])
    func doesNotCountOn(_ numbers: [Int]) {
        #expect(!RunningNumbers.countOn(numbers))
    }

    /// The step is written where it is above one, every number is on it and enough numbers
    /// show it: three with none gone, five with one gone or for a step of two (ADR 0182).
    @Test(
        arguments: [
            ([1, 2, 3, 4], "{seq}"), ([1, 2, 4, 7], "{seq}"), ([412, 413], "{seq}"),
            ([1, 2, 3, 4, 5, 6, 7, 8, 9, 100], "{seq}"),
            ([10, 20, 30, 40, 50], "{seq:+10}"), ([10, 20, 40, 50, 60], "{seq:+10}"),
            ([15, 25, 35, 45, 55], "{seq:5+10}"), ([4411, 4421, 4431, 4441, 4451], "{seq:1+10}"),
            ([0, 10, 20, 30, 40], "{seq:0+10}"), ([2, 4, 6, 8, 10], "{seq:+2}"),
            ([100, 200, 300, 400, 500, 10_000], "{seq:+100}"),
            ([10, 20, 30], "{seq:+10}"), ([10, 20, 30, 40], "{seq:+10}"),
            ([5, 10, 15], "{seq:+5}"), ([3, 6, 9], "{seq:+3}"), ([4411, 4421, 4431], "{seq:1+10}"),
            ([10, 10, 20, 20, 30], "{seq:+10}"),
            ([2, 4, 6], "{seq}"), ([2, 4, 6, 8], "{seq}"), ([1, 3, 5, 7], "{seq}"),
            ([10, 20, 40], "{seq}"), ([10, 20, 40, 50], "{seq}"),
            ([10, 10, 20, 20, 40, 50], "{seq}"),
            ([10, 20, 30, 40, 50, 60, 70, 80, 90, 95], "{seq:+5}"),
            ([10, 20, 30, 40, 50, 60, 70, 80, 90, 1005], "{seq}"),
        ] as [([Int], String)])
    func writesTheSeries(_ numbers: [Int], _ field: String) {
        #expect(RunningNumbers.field(for: numbers) == field)
    }

    @Test(arguments: [[1234, 1301, 1377], [10, 20], [7], []])
    func writesNoSeriesForNumbersThatDoNotCountOn(_ numbers: [Int]) {
        #expect(RunningNumbers.field(for: numbers) == nil)
    }

    /// With the numbers apart, a number is a plain `{seq}` whatever its step.
    @Test func keepsANumberByAStepApartAsAPlainSeries() {
        let names = [10, 20, 30, 40, 50].enumerated().map {
            "2025.0\($0 + 1).10 Report \($1).pdf"
        }
        let apart = FileNamePatternsModule().derivedTemplates(
            fromNames: names, folderName: "Documents", years: nil, partsStartingWithText: false,
            numbersApart: true)
        #expect(apart.first == "{date:yyyy.MM.dd} Report {seq}")
    }

    /// A new file gets the number a step above the highest.
    @Test func theSeriesWrittenFitsItsNamesAndCountsOnByItsStep() throws {
        let names = [10, 20, 30, 40, 50].map { "Plan \($0).pdf" }
        let written = FileNamePatternsModule().derivedTemplates(
            fromNames: names, folderName: "Documents", licence: .none)
        let template = try NameTemplate.parse(
            #require(written.first),
            fields: FileNamePatternsModule.fields + NameTemplate.Field.suppliedByTreewise
        ).get()
        #expect(names.allSatisfy { template.matches(ProposedName.stem(of: $0), fixed: [:]) })
        let next = template.names(
            from: [:],
            context: .init(
                siblingNames: names.map { ProposedName.stem(of: $0) }, currentName: "scan",
                fileYear: 2026)
        ).first?.name
        #expect(next == "Plan 60")
    }

    /// A number that is no series is read with the words beside it, so a name that fits
    /// keeps its number.
    @Test func readsANumberThatIsNoSeriesAsPartOfTheText() throws {
        let written = [
            "Acme Invoice 1234", "Bolt Invoice 1301", "Cito Invoice 1377", "Acme Quote 1502",
        ]
        let names = written.enumerated().map { "2025.0\($0 + 1).10 \($1).pdf" }
        let templates = FileNamePatternsModule().derivedTemplates(
            fromNames: names, folderName: "Documents", licence: .none)
        #expect(templates == ["{date:yyyy.MM.dd} {text}"])
        let template = try NameTemplate.parse(
            "{date:yyyy.MM.dd} {text}", fields: FileNamePatternsModule.fields
        ).get()
        #expect(names.allSatisfy { template.matches(ProposedName.stem(of: $0), fixed: [:]) })
    }

    /// A new file with such a number in its name is offered it as its text, no next number.
    @Test func givesANameItsNumberAsText() async throws {
        let request = NameRequest(
            id: "1", name: "Bolt Invoice 1700.pdf", contentType: "com.adobe.pdf", byteCount: nil,
            created: nil, modified: nil, suggestedDate: nil, siblingNames: [],
            folderName: "Documents")
        let values = try await FileNamePatternsModule().fieldValues(for: request)
        #expect(values.first?["text"] == .text("Bolt Invoice 1700"))
    }

    /// The reading a module asks for that knows each document's number.
    @Test func keepsANumberApartWhenAskedTo() {
        let names = [1234, 1301, 1377, 1502].enumerated().map {
            "2025.0\($0 + 1).10 Acme Invoice \($1).pdf"
        }
        let apart = FileNamePatternsModule().derivedTemplates(
            fromNames: names, folderName: "Documents", years: nil, partsStartingWithText: false,
            numbersApart: true)
        #expect(apart.first == "{date:yyyy.MM.dd} Acme Invoice {seq}")
        let alone = FileNamePatternsModule().derivedTemplates(
            fromNames: names, folderName: "Documents", licence: .none)
        #expect(alone.first == "{date:yyyy.MM.dd} Acme Invoice {text}")
    }
}
