import Testing
import TreewiseCore

/// Which folders below one pointed at Treewise reads (ADR 0186).
@Suite struct SmartFilingScopeTests {
    private static let tree = [
        [], ["Contracts"], ["2018", "Salary"], ["2021", "Salary"], ["2025", "Salary"],
        ["2025", "Salary", "Bonus"], ["2025", "Accountant"], ["2024", "Accountant"],
    ]

    private func read(_ source: SmartFilingSource, in tree: [[String]] = tree) -> [[String]] {
        let scope = SmartFilingScope(source, folders: tree)
        return tree.filter { scope.reads($0) }
    }

    @Test func readsTheLastFiveYearsAndFoldersOfNoYear() {
        #expect(
            read(SmartFilingSource()) == Self.tree.filter { $0 != ["2018", "Salary"] })
    }

    @Test func countsTheYearsFromTheNewestThere() {
        let old = [["2010"], ["2014"], ["2009"]]
        #expect(read(SmartFilingSource(), in: old) == [["2010"], ["2014"]])
    }

    @Test func readsEveryYearWhenAskedTo() {
        #expect(read(SmartFilingSource(years: nil)) == Self.tree)
    }

    @Test func leavesAFolderOutInEveryYearWithWhatIsInIt() {
        var source = SmartFilingSource()
        source.leftOut = [["{year}", "Salary"]]
        #expect(
            read(source) == [[], ["Contracts"], ["2025", "Accountant"], ["2024", "Accountant"]])
    }

    @Test(arguments: ["Accountant", "accountant", "acc*", "*count*", " Accountant "])
    func leavesFoldersOutByName(pattern: String) {
        var source = SmartFilingSource()
        source.leftOutNames = [pattern]
        #expect(!read(source).contains(["2025", "Accountant"]))
        #expect(read(source).contains(["2025", "Salary"]))
    }

    @Test(arguments: ["", "  ", "count", "Sal.ry"])
    func aPatternThatFitsNoNameLeavesNothingOut(pattern: String) {
        var source = SmartFilingSource()
        source.leftOutNames = [pattern]
        #expect(read(source).count == read(SmartFilingSource()).count)
    }

    @Test func aFolderLeftOutDoesNotDecideTheNewestYear() {
        var source = SmartFilingSource(years: 1)
        source.leftOut = [["Plans {year}"]]
        #expect(read(source, in: [["Plans 2030"], ["2025"], ["2024"]]) == [["2025"]])
    }

    @Test func aFolderOfCopiesIsLeftOutUntilTheUserTicksIt() {
        var source = SmartFilingSource()
        source.found(copies: [["{year}", "Accountant"]])
        #expect(source.leftOut == [["{year}", "Accountant"]])
        source.setReads(["{year}", "Accountant"], true)
        #expect(source.leftOut.isEmpty)
        source.found(copies: [["{year}", "Accountant"]])
        #expect(source.leftOut.isEmpty, "the user's tick stays")
        source.setReads(["{year}", "Accountant"], false)
        #expect(source.leftOut == [["{year}", "Accountant"]])
    }
}
