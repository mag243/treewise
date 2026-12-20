import Testing
import TreewiseCore

/// One folder in every year: the year in a folder's path as a mark (ADR 0185).
@Suite struct FilingYearTests {
    @Test(arguments: [
        (["2025", "Salary"], ["{year}", "Salary"], 2025),
        (["Tax 2024"], ["Tax {year}"], 2024),
        (["2025", "Tax 2025"], ["{year}", "Tax {year}"], 2025),
    ])
    func marksTheYearInAFolder(folders: [String], marked: [String], year: Int) {
        let place = FilingYear.place(of: folders)
        #expect(place.folders == marked)
        #expect(place.year == year)
        #expect(FilingYear.folders(marked, in: year) == folders)
    }

    @Test(arguments: [["Order 120345"], ["Room 3000"], ["1234"], []])
    func leavesWhatIsNoYear(folders: [String]) {
        let place = FilingYear.place(of: folders)
        #expect(place.folders == folders)
        #expect(place.year == nil)
    }
}
