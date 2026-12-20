import Testing
import TreewiseCore

/// One folder in every year: the year in a folder's path as a mark (ADR 0185, ADR 0190).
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

    @Test(arguments: [
        (["2024-2025"], ["{year}-{year+1}"], ["2025-2026"]),
        (["2025", "Return 2024"], ["{year}", "Return {year-1}"], ["2026", "Return 2025"]),
        (["Tax 2024 (filed 2025)"], ["Tax {year} (filed {year+1})"], ["Tax 2025 (filed 2026)"]),
    ])
    func writesASecondYearAsItsDistance(folders: [String], marked: [String], next: [String]) {
        let place = FilingYear.place(of: folders)
        #expect(place.folders == marked)
        #expect(FilingYear.folders(marked, in: place.year.map { $0 + 1 }) == next)
    }

    @Test func takesTheFirstFolderThatIsAYearAlone() {
        let place = FilingYear.place(of: ["Since 2019", "2025", "Salary"])
        #expect(place.folders == ["Since 2019", "{year}", "Salary"])
        #expect(place.year == 2025)
    }

    @Test(arguments: [
        ("{year}", true), ("Tax {year+1}", true), ("Tax {year-2}", true), ("2025", false),
    ])
    func knowsAFolderStillMarked(folder: String, isMarked: Bool) {
        #expect(FilingYear.isMarked(folder) == isMarked)
    }

    @Test func leavesTheMarksOutOfAName() {
        #expect(FilingYear.withoutMarks("Tax {year} (filed {year+1})") == "Tax   (filed  )")
    }
}
