import Testing
import TreewiseCore

/// A month, a quarter or a half in a folder's path as a mark, where its siblings of every year
/// make a run (ADR 0190).
@Suite struct SmartFilingPeriodsTests {
    @Test func takesTheMonthsOfEveryYearTogether() {
        let periods = SmartFilingPeriods([["2025", "09"], ["2025", "10"], ["2026", "01"]])
        let place = periods.place(of: ["2026", "01"])
        #expect(place.folders == ["{year}", "{month:MM}"])
        #expect(place.year == 2026)
        #expect(place.period == SmartFilingPeriod(repeating: .month, occurrence: 1))
    }

    @Test func marksTheFoldersBelowAMonthToo() {
        let periods = SmartFilingPeriods([
            ["2025", "01", "Salary"], ["2025", "02", "Salary"], ["2025", "07", "Salary"],
        ])
        #expect(
            periods.place(of: ["2025", "07", "Salary"]).folders == [
                "{year}", "{month:MM}", "Salary",
            ])
    }

    @Test(arguments: [
        [["01"], ["02"]],
        [["01"], ["02"], ["03"], ["13"]],
        [["Mei"]],
    ])
    func leavesWhatIsNoRunOfMonths(paths: [[String]]) {
        let periods = SmartFilingPeriods(paths)
        for path in paths {
            #expect(periods.place(of: path).folders == path)
            #expect(periods.place(of: path).period == nil)
        }
    }

    @Test func readsMonthsByTheirNames() {
        let periods = SmartFilingPeriods([["03 Maart"], ["04 April"], ["05 Mei"]])
        let place = periods.place(of: ["05 Mei"])
        #expect(place.folders == ["{Month:MM MMMM@nl}"])
        #expect(place.period == SmartFilingPeriod(repeating: .month, occurrence: 5))
    }

    @Test func readsAMonthBesideTheYearInOneName() {
        let periods = SmartFilingPeriods([
            ["Salary", "2025-01"], ["Salary", "2025-02"], ["Salary", "2026-03"],
        ])
        let place = periods.place(of: ["Salary", "2026-03"])
        #expect(place.folders == ["Salary", "{year}-{month:MM}"])
        #expect(place.year == 2026)
    }

    @Test func takesTwoQuartersForARun() {
        let periods = SmartFilingPeriods([["2025", "Q1"], ["2025", "Q3"]])
        let place = periods.place(of: ["2025", "Q3"])
        #expect(place.folders == ["{year}", "Q{quarter}"])
        #expect(place.period == SmartFilingPeriod(repeating: .quarter, occurrence: 3))
    }

    @Test func takesBothHalvesAndNotOne() {
        #expect(SmartFilingPeriods([["H1"], ["H2"]]).place(of: ["H2"]).folders == ["H{half}"])
        #expect(SmartFilingPeriods([["H1"]]).place(of: ["H1"]).period == nil)
    }

    @Test(
        arguments: [
            (["{year}", "{Month:MM MMMM@nl}", "Salary"], 4, ["2026", "04 April", "Salary"]),
            (["{year}", "{month:MM MMMM@nl}"], 3, ["2026", "03 maart"]),
            (["{year}", "Q{quarter}"], 8, ["2026", "Q3"]),
            (["{year}-H{half}"], 7, ["2026-H2"]),
            (["{year}", "{month:MM}"], Int?.none, ["2026", "{month:MM}"]),
        ])
    func writesTheFoldersOfAYearAndAMonth(marked: [String], month: Int?, folders: [String]) {
        #expect(SmartFilingPeriods.folders(marked, in: 2026, month: month) == folders)
    }

    @Test(arguments: [
        ("{month:MM}", true), ("{Month:MMMM@nl}", true), ("Q{quarter}", true), ("H{half}", true),
        ("{year}", true), ("03", false),
    ])
    func knowsAFolderStillMarked(folder: String, isMarked: Bool) {
        #expect(SmartFilingPeriods.isMarked(folder) == isMarked)
    }

    @Test(arguments: [
        ("{month:MM MMMM@nl}", "{month}"), ("{year}-{Month:MMMM@de}", "{year}-{month}"),
        ("Q{quarter}", "Q{quarter}"), ("Salary", "Salary"),
    ])
    func showsAMonthAsOneMark(folder: String, shown: String) {
        #expect(SmartFilingPeriods.shown(folder) == shown)
    }

    @Test(arguments: [(1, 1, 1), (3, 1, 1), (4, 2, 1), (7, 3, 2), (12, 4, 2)])
    func findsTheQuarterAndTheHalfOfAMonth(month: Int, quarter: Int, half: Int) {
        #expect(SmartFilingPeriod(repeating: .month, month: month).occurrence == month)
        #expect(SmartFilingPeriod(repeating: .quarter, month: month).occurrence == quarter)
        #expect(SmartFilingPeriod(repeating: .half, month: month).occurrence == half)
    }
}
