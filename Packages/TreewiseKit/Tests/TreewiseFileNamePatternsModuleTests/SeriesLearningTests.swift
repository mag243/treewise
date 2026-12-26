import Testing
import TreewiseCore
import TreewiseModuleInterface

@testable import TreewiseFileNamePatternsModule

/// A series learned from complete years, in one folder or with the same folder a year
/// before (ADR 0090): its start from one complete year, its end only from two that end alike
/// (ADR 0193). The names are invented, in the shapes real folders have.
@Suite struct SeriesLearningTests {
    private func recognize(
        _ names: [String], folder: String = "Documents", year: Int? = nil, before: [String] = []
    ) -> String? {
        let years = year.map { FolderYears(year: $0, namesYearBefore: before) }
        return PatternRecognizer.template(fromNames: names, folderName: folder, years: years)
    }

    private static func names(_ prefix: String, _ numbers: some Sequence<Int>, zeros: Int = 0)
        -> [String]
    {
        numbers.map { number in
            let written = String(number)
            return prefix + String(repeating: "0", count: max(0, zeros - written.count)) + written
                + ".pdf"
        }
    }

    // MARK: Within one folder

    /// One complete year shows that the numbers start again, not where they stop.
    @Test func oneYearGivesASeriesWithoutAnEnd() {
        let names = Self.names("Salary 2025.", 1...24) + Self.names("Salary 2026.", 1...5)
        #expect(recognize(names) == "Salary {year}.{seq}")
    }

    @Test func twoYearsThatEndAlikeGiveTheEnd() {
        let names =
            Self.names("Salary 2024.", 1...24) + Self.names("Salary 2025.", 1...24)
            + Self.names("Salary 2026.", 1...5)
        #expect(recognize(names) == "Salary {year}.{seq:24:1}")
    }

    @Test func oneYearWithLeadingZerosKeepsItsWidth() {
        let names =
            Self.names("Salary 2025.", 1...24, zeros: 3)
            + Self.names("Salary 2026.", 1...5, zeros: 3)
        #expect(recognize(names) == "Salary {year}.{seq:1-:3}")
    }

    @Test func twoYearsWithLeadingZerosGiveTheEndInItsWidth() {
        let names =
            Self.names("Salary 2024.", 1...24, zeros: 2)
            + Self.names("Salary 2025.", 1...24, zeros: 2)
            + Self.names("Salary 2026.", 1...5, zeros: 2)
        #expect(recognize(names) == "Salary {year}.{seq:24}")
    }

    @Test func oneYearThatStartsAboveOneStartsThereWithoutAnEnd() {
        let names = Self.names("Task 2025.", 2...4) + Self.names("Task 2026.", [2])
        #expect(recognize(names, folder: "Tasks") == "Task {year}.{seq:2-}")
    }

    @Test func twoYearsThatStartAboveOneAndEndAlikeGiveTheRange() {
        let names =
            Self.names("Task 2024.", 2...4) + Self.names("Task 2025.", 2...4)
            + Self.names("Task 2026.", [2])
        #expect(recognize(names, folder: "Tasks") == "Task {year}.{seq:2-4}")
    }

    /// An invoice past last year's count still gets a number.
    @Test func thisYearMayGoPastTheOneYearBefore() {
        let names = Self.names("Invoice 2025.", 1...20) + Self.names("Invoice 2026.", 1...21)
        #expect(recognize(names, folder: "Invoices") == "Invoice {year}.{seq}")
    }

    @Test func learnsAListWhenTwoYearsSkipTheSameNumbers() {
        let names =
            Self.names("Report 2024.", [5, 10, 15, 20], zeros: 2)
            + Self.names("Report 2025.", [5, 10, 15, 20], zeros: 2)
            + Self.names("Report 2026.", [5], zeros: 2)
        #expect(recognize(names, folder: "Reports") == "Report {year}.{seq:5,10,15,20}")
    }

    @Test func oneYearThatStepsEvenlyIsAStepWithoutAnEnd() {
        let names = Self.names("Report 2025.", [2, 4, 6, 8]) + Self.names("Report 2026.", [2, 4])
        #expect(recognize(names, folder: "Reports") == "Report {year}.{seq:+2}")
    }

    @Test func aGapOfOneYearGivesNoEnd() {
        let names = Self.names("Report 2025.", [1, 2, 4, 5, 6]) + Self.names("Report 2026.", [1])
        #expect(recognize(names, folder: "Reports") == "Report {year}.{seq}")
    }

    @Test func twoYearsWithTheSameGapGiveAList() {
        let names =
            Self.names("Report 2024.", [1, 2, 4, 5, 6])
            + Self.names("Report 2025.", [1, 2, 4, 5, 6])
            + Self.names("Report 2026.", [1])
        #expect(recognize(names, folder: "Reports") == "Report {year}.{seq:1,2,4,5,6}")
    }

    @Test func keepsCountingWhenTheYearsEndOnOtherNumbers() {
        let names =
            Self.names("Salary 2024.", 1...24) + Self.names("Salary 2025.", 1...20)
            + Self.names("Salary 2026.", 1...2)
        #expect(recognize(names) == "Salary {year}.{seq}")
    }

    @Test func keepsCountingWithoutACompleteYear() {
        #expect(recognize(Self.names("Salary 2026.", 1...17)) == "Salary {year}.{seq}")
    }

    /// This year past an end two years agree on shows the end was none.
    @Test func keepsCountingWhenThisYearGoesBeyondAnEndOfTwoYears() {
        let names =
            Self.names("Salary 2024.", 1...12) + Self.names("Salary 2025.", 1...12)
            + Self.names("Salary 2026.", 1...14)
        #expect(recognize(names) == "Salary {year}.{seq}")
    }

    @Test func monthsAreAPeriod() {
        let names =
            Self.names("Salary 2025-", 1...12, zeros: 2)
            + Self.names("Salary 2026-", 1...3, zeros: 2)
        #expect(recognize(names) == "Salary {year}-{month:next}")
    }

    @Test func aHalfYearIsAPeriod() {
        let names = ["Report 2025.H1.pdf", "Report 2025.H2.pdf", "Report 2026.H1.pdf"]
        #expect(recognize(names, folder: "Reports") == "Report {year}.H{half:next}")
    }

    // MARK: With the same folder a year before

    @Test func learnsFromTheYearBeforeInAFolderPerYear() {
        let names = Self.names("Salary 2026.", 1...5)
        let before = Self.names("Salary 2025.", 1...24)
        #expect(recognize(names, year: 2026, before: before) == "Salary {year}.{seq}")
    }

    @Test func learnsANumberWithoutAYearInItsNameByTheFoldersYear() {
        let names = Self.names("Slip ", 2...3)
        let before = Self.names("Slip ", 2...24)
        #expect(recognize(names, year: 2026, before: before) == "Slip {seq:2-}")
    }

    @Test func aNewYearsFolderTakesThePatternOfTheYearBefore() {
        let before = Self.names("Salary 2025.", 1...24)
        #expect(recognize([], year: 2026, before: before) == "Salary {year}.{seq}")
        #expect(
            recognize(["Salary 2026.1.pdf"], year: 2026, before: before)
                == "Salary {year}.{seq}")
    }

    @Test func aYearThatIsTheFoldersOwnIsTheYear() {
        let before = ["Tax return 2025.pdf", "Tax assessment 2025.pdf", "Tax notice 2025.pdf"]
        #expect(recognize([], folder: "Letters", year: 2026, before: before) == "{text} {year}")
    }

    @Test func aFolderThatIsItsYearIsReadAsTheYearBefore() {
        let names = Self.names("Invoice 2026.", 1...2)
        let before = Self.names("Invoice 2025.", 1...12)
        #expect(
            recognize(names, folder: "2026", year: 2026, before: before)
                == "Invoice {folder}.{seq}")
    }

    /// The words are this year's, and the series is learned from last year's names.
    @Test func thisYearsOwnWordsComeFirstWhenItHasNamesEnough() {
        let names = ["Wage 2026.1.pdf", "Wage 2026.2.pdf", "Wage 2026.3.pdf"]
        let before = Self.names("Salary 2025.", 1...24)
        #expect(recognize(names, year: 2026, before: before) == "Wage {year}.{seq}")
    }

    @Test func aNewYearsFolderTakesLastYearsWords() {
        let before = Self.names("Salary 2025.", 1...24)
        #expect(
            recognize(["Wage 2026.1.pdf"], year: 2026, before: before)
                == "{text} {year}.{seq}")
    }

    @Test func theFoldersYearAloneMakesAYearInTheNamesTheYear() {
        let names = ["Tax return 2026.pdf", "Tax assessment 2026.pdf", "Tax notice 2026.pdf"]
        #expect(recognize(names, folder: "Letters", year: 2026) == "{text} {year}")
    }

    /// A series that steps evenly comes before the months (ADR 0090).
    @Test func paddedNumbersThatStepEvenlyAfterAYearAreAStep() {
        let names =
            Self.names("Report 2025.", [2, 4, 6, 8], zeros: 2)
            + Self.names("Report 2026.", [2], zeros: 2)
        #expect(recognize(names, folder: "Reports") == "Report {year}.{seq:+2:2}")
    }

    @Test func paddedNumbersThatStepEvenlyInTwoYearsAreAList() {
        let names =
            Self.names("Report 2024.", [2, 4, 6, 8], zeros: 2)
            + Self.names("Report 2025.", [2, 4, 6, 8], zeros: 2)
            + Self.names("Report 2026.", [2], zeros: 2)
        #expect(recognize(names, folder: "Reports") == "Report {year}.{seq:2,4,6,8:2}")
    }

    @Test func paddedNumbersAfterAYearWithoutACompleteYearAreMonths() {
        let names = Self.names("Report 2026.", [2, 4, 6], zeros: 2)
        #expect(recognize(names, folder: "Reports") == "Report {year}.{month:next}")
    }

    @Test func paddedNumbersThatStepUnevenlyAfterAYearAreMonths() {
        let names =
            Self.names("Report 2025.", [1, 2, 4, 5, 6], zeros: 2)
            + Self.names("Report 2026.", [1], zeros: 2)
        #expect(recognize(names, folder: "Reports") == "Report {year}.{month:next}")
    }

    /// One complete year that steps evenly is a step: an even step is no missing file.
    @Test func aNewYearsFolderLearnsAStepFromOneYearThatStepsEvenly() {
        let before = Self.names("Report 2025.", [2, 4, 6, 8])
        #expect(
            recognize(["Report 2026.2.pdf"], folder: "Reports", year: 2026, before: before)
                == "Report {year}.{seq:+2}")
    }

    @Test func oneYearThatStepsEvenlyByFiveIsAStep() {
        let names = Self.names("Report 2025.", [5, 10, 15, 20]) + Self.names("Report 2026.", [5])
        #expect(recognize(names, folder: "Reports") == "Report {year}.{seq:+5}")
    }

    /// Two numbers show one step, which may be a missing file.
    @Test func twoNumbersOfOneYearAreNoStep() {
        let names = Self.names("Report 2025.", [1, 3]) + Self.names("Report 2026.", [1])
        #expect(recognize(names, folder: "Reports") == "Report {year}.{seq}")
    }

    @Test func aYearThatStepsEvenlyIsStillTheYear() {
        let before = ["Review 2019.pdf", "Review 2021.pdf", "Review 2023.pdf"]
        #expect(
            recognize(["Review 2026.pdf"], folder: "Reviews", year: 2026, before: before)
                == "Review {year}")
    }

    @Test func withoutTheYearBeforeItReadsAsBefore() {
        #expect(recognize(Self.names("Slip ", 1...3), year: nil) == "Slip {seq}")
    }

    /// Numbers far apart are read from the numbers themselves, not from every number
    /// between them.
    @Test func learnsAListOfNumbersFarApart() {
        let numbers = ["1", "2", "4000000000"]
        let learned = SeriesLearner.series(
            values: numbers + numbers, years: [2024, 2024, 2024, 2025, 2025, 2025], latest: 2026)
        #expect(learned?.field == "{seq:1,2,4000000000:1}")
    }
}
