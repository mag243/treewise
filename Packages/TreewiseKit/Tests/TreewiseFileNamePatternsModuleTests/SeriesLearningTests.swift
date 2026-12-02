import Testing
import TreewiseCore
import TreewiseModuleInterface

@testable import TreewiseFileNamePatternsModule

/// A series learned from complete years, in one folder or with the same folder a year
/// before (ADR 0090). The names are invented, in the shapes real folders have.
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

    @Test func learnsARangeThatStartsAgainEachYear() {
        let names = Self.names("Salary 2025.", 1...24) + Self.names("Salary 2026.", 1...5)
        #expect(recognize(names) == "Salary {year}.{seq:24:1}")
    }

    @Test func learnsARangeWrittenWithLeadingZeros() {
        let names =
            Self.names("Salary 2025.", 1...24, zeros: 2)
            + Self.names("Salary 2026.", 1...5, zeros: 2)
        #expect(recognize(names) == "Salary {year}.{seq:24}")
    }

    @Test func learnsARangeThatStartsAboveOne() {
        let names = Self.names("Task 2025.", 2...4) + Self.names("Task 2026.", [2])
        #expect(recognize(names, folder: "Tasks") == "Task {year}.{seq:2-4}")
    }

    @Test func learnsAListWhenTwoYearsSkipTheSameNumbers() {
        let names =
            Self.names("Report 2024.", [5, 10, 15, 20], zeros: 2)
            + Self.names("Report 2025.", [5, 10, 15, 20], zeros: 2)
            + Self.names("Report 2026.", [5], zeros: 2)
        #expect(recognize(names, folder: "Reports") == "Report {year}.{seq:5,10,15,20}")
    }

    @Test func learnsAListWhenThisYearSkipsTheGapToo() {
        let names = Self.names("Report 2025.", [2, 4, 6, 8]) + Self.names("Report 2026.", [2, 4])
        #expect(recognize(names, folder: "Reports") == "Report {year}.{seq:2,4,6,8}")
    }

    @Test func aGapOnlyOneYearShowsMakesARange() {
        let names = Self.names("Report 2025.", [1, 2, 4, 5, 6]) + Self.names("Report 2026.", [1])
        #expect(recognize(names, folder: "Reports") == "Report {year}.{seq:6}")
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

    @Test func keepsCountingWhenThisYearGoesBeyondTheLastYear() {
        let names = Self.names("Salary 2025.", 1...12) + Self.names("Salary 2026.", 1...14)
        #expect(recognize(names) == "Salary {year}.{seq}")
    }

    @Test func monthsStayAFixedSeries() {
        let names =
            Self.names("Salary 2025-", 1...12, zeros: 2)
            + Self.names("Salary 2026-", 1...3, zeros: 2)
        #expect(recognize(names) == "Salary {year}-{seq:12}")
    }

    @Test func aHalfYearIsASeriesOfTwo() {
        let names = ["Report 2025.H1.pdf", "Report 2025.H2.pdf", "Report 2026.H1.pdf"]
        #expect(recognize(names, folder: "Reports") == "Report {year}.H{seq:2}")
    }

    // MARK: With the same folder a year before

    @Test func learnsFromTheYearBeforeInAFolderPerYear() {
        let names = Self.names("Salary 2026.", 1...5)
        let before = Self.names("Salary 2025.", 1...24)
        #expect(recognize(names, year: 2026, before: before) == "Salary {year}.{seq:24:1}")
    }

    @Test func learnsANumberWithoutAYearInItsNameByTheFoldersYear() {
        let names = Self.names("Slip ", 1...3)
        let before = Self.names("Slip ", 1...24)
        #expect(recognize(names, year: 2026, before: before) == "Slip {seq:24:1}")
    }

    @Test func aNewYearsFolderTakesThePatternOfTheYearBefore() {
        let before = Self.names("Salary 2025.", 1...24)
        #expect(recognize([], year: 2026, before: before) == "Salary {year}.{seq:24:1}")
        #expect(
            recognize(["Salary 2026.1.pdf"], year: 2026, before: before)
                == "Salary {year}.{seq:24:1}")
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
                == "Invoice {folder}.{seq:12:1}")
    }

    /// The words are this year's, and the series is learned from last year's names.
    @Test func thisYearsOwnWordsComeFirstWhenItHasNamesEnough() {
        let names = ["Wage 2026.1.pdf", "Wage 2026.2.pdf", "Wage 2026.3.pdf"]
        let before = Self.names("Salary 2025.", 1...24)
        #expect(recognize(names, year: 2026, before: before) == "Wage {year}.{seq:24:1}")
    }

    @Test func aNewYearsFolderTakesLastYearsWords() {
        let before = Self.names("Salary 2025.", 1...24)
        #expect(
            recognize(["Wage 2026.1.pdf"], year: 2026, before: before)
                == "{text} {year}.{seq:24:1}")
    }

    @Test func theFoldersYearAloneMakesAYearInTheNamesTheYear() {
        let names = ["Tax return 2026.pdf", "Tax assessment 2026.pdf", "Tax notice 2026.pdf"]
        #expect(recognize(names, folder: "Letters", year: 2026) == "{text} {year}")
    }

    /// A list that steps evenly comes before the months (ADR 0090).
    @Test func paddedNumbersThatStepEvenlyAfterAYearAreAList() {
        let names =
            Self.names("Report 2025.", [2, 4, 6, 8], zeros: 2)
            + Self.names("Report 2026.", [2], zeros: 2)
        #expect(recognize(names, folder: "Reports") == "Report {year}.{seq:2,4,6,8:2}")
    }

    @Test func paddedNumbersAfterAYearWithoutACompleteYearAreMonths() {
        let names = Self.names("Report 2026.", [2, 4, 6], zeros: 2)
        #expect(recognize(names, folder: "Reports") == "Report {year}.{seq:12}")
    }

    @Test func paddedNumbersThatStepUnevenlyAfterAYearAreMonths() {
        let names =
            Self.names("Report 2025.", [1, 2, 4, 5, 6], zeros: 2)
            + Self.names("Report 2026.", [1], zeros: 2)
        #expect(recognize(names, folder: "Reports") == "Report {year}.{seq:12}")
    }

    /// One complete year that steps evenly is a list: an even step is no missing file.
    @Test func aNewYearsFolderLearnsAListFromOneYearThatStepsEvenly() {
        let before = Self.names("Report 2025.", [2, 4, 6, 8])
        #expect(
            recognize(["Report 2026.2.pdf"], folder: "Reports", year: 2026, before: before)
                == "Report {year}.{seq:2,4,6,8}")
    }

    @Test func oneYearThatStepsEvenlyByFiveIsAList() {
        let names = Self.names("Report 2025.", [5, 10, 15, 20]) + Self.names("Report 2026.", [5])
        #expect(recognize(names, folder: "Reports") == "Report {year}.{seq:5,10,15,20:1}")
    }

    /// Two numbers show one step, which may be a missing file.
    @Test func twoNumbersOfOneYearAreNoList() {
        let names = Self.names("Report 2025.", [1, 3]) + Self.names("Report 2026.", [1])
        #expect(recognize(names, folder: "Reports") == "Report {year}.{seq:3}")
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
