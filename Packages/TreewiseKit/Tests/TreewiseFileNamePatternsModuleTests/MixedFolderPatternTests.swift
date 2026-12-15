import Testing
import TreewiseCore
import TreewiseModuleInterface

@testable import TreewiseFileNamePatternsModule

/// The pattern of a folder most of whose names are from one sender (ADR 0064, ADR 0067).
/// The names are invented.
@Suite struct MixedFolderPatternTests {
    /// Twenty dated names, all but `odd` of them from one sender.
    private static func mostlyFromOneSender(odd: Int) -> [String] {
        let subjects = ["Invoice for the roof", "Quote", "Reminder", "Letter about the hedge"]
        let others = ["Bakery", "Town Hall", "Waterworks", "Print Shop"]
        return (0..<20).map { index in
            let date = "2025.\(String(format: "%02d", index % 12 + 1)).1\(index % 10)"
            let subject = subjects[index % subjects.count]
            return index < odd
                ? "\(date) \(others[index % others.count]) \(subject).pdf"
                : "\(date) Acme - \(subject).pdf"
        }
    }

    /// One odd name among twenty does not make the folder's pattern the plainer one that
    /// fits it too: what most names share stays fixed text (ADR 0067).
    @Test func keepsTheSharedSenderWhereOneNameIsOdd() {
        let templates = FileNamePatternsModule().derivedTemplates(
            fromNames: Self.mostlyFromOneSender(odd: 1), folderName: "Bills", licence: .none)
        #expect(templates == ["{date:yyyy.MM.dd} Acme - {text}"])
    }

    /// Odd names that are alike in nothing but their date are no part of a choice: beside
    /// `{text}` the other part would say nothing (ADR 0064). Their own plain pattern fits
    /// every name and goes first, with the sender's beside it.
    @Test func makesNoChoiceWithAPartOfTextAlone() {
        let templates = FileNamePatternsModule().derivedTemplates(
            fromNames: Self.mostlyFromOneSender(odd: 4), folderName: "Bills", licence: .none)
        #expect(templates == ["{date:yyyy.MM.dd} {text}", "{date:yyyy.MM.dd} Acme - {text}"])
    }

    /// The largest sender of a mixed folder is no part of its pattern: the names of the
    /// others would be proposed with it (ADR 0067).
    @Test func leavesOutASenderFewerThanFourInFiveNamesShare() {
        let others = [
            "2025.01.10 Bakery - Cake.pdf", "2025.02.11 Town Hall 4471 notice.pdf",
            "2025.03.12 Waterworks, new meter (2).pdf", "2025.06.15 Dentist.pdf",
            "2025.04.13 Print Shop - 40 posters - paid.pdf", "2025.05.14 Bank statement 3.pdf",
            "2025.07.16 School - Trip to the zoo.pdf", "2025.08.17 Garage MOT 2025.pdf",
            "2025.09.18 Garden centre & co.pdf",
        ]
        let fromOne = Self.mostlyFromOneSender(odd: 0).prefix(11)
        let templates = FileNamePatternsModule().derivedTemplates(
            fromNames: others + fromOne, folderName: "Bills", licence: .none)
        #expect(templates.first == "{date:yyyy.MM.dd} {text}")
    }
}
