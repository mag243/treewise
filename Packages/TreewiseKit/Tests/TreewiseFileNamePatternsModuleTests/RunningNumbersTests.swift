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
