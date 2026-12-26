import Testing
import TreewiseCore
import TreewiseModuleInterface

@testable import TreewiseFileNamePatternsModule

/// The period in a folder's names, and its distance from the dates there (ADR 0207).
@Suite struct PeriodLearningTests {
    private func recognize(
        _ names: [String], folder: String = "Tax", year: Int? = nil, before: [String] = []
    ) -> String? {
        FileNamePatternsModule().derivedTemplates(
            fromNames: names, folderName: folder,
            years: year.map { FolderYears(year: $0, namesYearBefore: before) }, licence: .none
        ).first
    }

    @Test func aRegularDistanceIsWrittenInThePattern() {
        let names = [
            "2025.11.20 Payroll 2025.10.pdf", "2025.12.18 Payroll 2025.11.pdf",
            "2026.01.21 Payroll 2025.12.pdf", "2026.02.18 Payroll 2026.01.pdf",
        ]
        #expect(recognize(names) == "{date:yyyy.MM.dd} Payroll {year}.{month:-1}")
    }

    @Test(arguments: [
        (
            ["2026-03-02 Rent 2026-03", "2026-04-01 Rent 2026-04", "2026-05-04 Rent 2026-05"],
            "{date:yyyy-MM-dd} Rent {year}-{month}"
        ),
        (
            ["2025-12-20 Rent 2026-01", "2026-01-22 Rent 2026-02", "2026-02-20 Rent 2026-03"],
            "{date:yyyy-MM-dd} Rent {year}-{month:+1}"
        ),
        (
            [
                "2026-01-05 Hours 2026 W01", "2026-01-12 Hours 2026 W02",
                "2025-12-29 Hours 2025 W52",
            ],
            "{date:yyyy-MM-dd} Hours {year} W{week:-1}"
        ),
        (
            [
                "2026-01-20 Report H2 2025", "2026-07-20 Report H1 2026",
                "2027-01-19 Report H2 2026",
            ],
            "{date:yyyy-MM-dd} Report H{half:-1} {year}"
        ),
    ])
    func everyKindOfPeriodKeepsItsDistance(_ names: [String], _ pattern: String) {
        #expect(recognize(names.map { $0 + ".pdf" }) == pattern)
    }

    @Test func withoutARegularDistanceItGoesOnFromTheLast() {
        let names = [
            "2026-02-10 Rent 2026-01.pdf", "2026-05-10 Rent 2026-02.pdf",
            "2026-05-10 Rent 2026-03.pdf",
        ]
        #expect(recognize(names) == "{date:yyyy-MM-dd} Rent {year}-{month:next}")
    }

    @Test func fourInFiveWithOneDistanceAreEnough() {
        let regular = (2...5).map { "2026-0\($0)-20 Rent 2026-0\($0 - 1).pdf" }
        #expect(
            recognize(regular + ["2026-09-01 Rent 2026-05.pdf"])
                == "{date:yyyy-MM-dd} Rent {year}-{month:-1}")
        #expect(
            recognize(regular.dropLast() + ["2026-09-01 Rent 2026-05.pdf"])
                == "{date:yyyy-MM-dd} Rent {year}-{month:next}")
    }

    @Test func withoutAYearInTheNameTheNearestPeriodCounts() {
        let names = [
            "2026-01-20 VAT Q4.pdf", "2026-04-20 VAT Q1.pdf", "2026-07-20 VAT Q2.pdf",
        ]
        #expect(recognize(names) == "{date:yyyy-MM-dd} VAT Q{quarter:-1}")
    }

    @Test func aNewYearsFolderLearnsItFromTheYearBefore() {
        let before = (2...6).map { "2025-0\($0)-20 Rent 2025-0\($0 - 1).pdf" }
        #expect(
            recognize([], year: 2026, before: before)
                == "{date:yyyy-MM-dd} Rent {year}-{month:-1}")
    }
}
