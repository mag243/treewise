import Testing
import TreewiseUI

/// How the folders below one learned from are named in a list: by their own name.
@Suite struct SmartFilingFolderNamesTests {
    private func names(_ folders: [[String]]) -> [String] {
        let names = SmartFilingFolderNames(of: folders, below: "/Users/me/Papers")
        return folders.map { folder in
            let name = names.name(of: folder)
            return name.above.map { "\(name.own) (\($0))" } ?? name.own
        }
    }

    @Test func aFolderHasItsOwnNameWithoutTheYearAbove() {
        #expect(
            names([["{year}", "Energy"], ["{year}", "Tax", "Letters"]]) == ["Energy", "Letters"])
    }

    @Test func aYearInANameIsLeftOut() {
        #expect(names([["Invoices {year}"], ["Bank", "{year}-{month}"]]) == ["Invoices", "Bank"])
    }

    @Test func theFolderItselfHasItsName() {
        #expect(names([[], ["{year}"], ["Tax"]]) == ["Papers", "Papers ({year})", "Tax"])
    }

    @Test func namesThatAreTheSameSayTheFolderAbove() {
        #expect(
            names([["Acme", "Invoices"], ["Globex", "{year}", "invoices"], ["Invoices"], ["Tax"]])
                == ["Invoices (Acme)", "invoices (Globex)", "Invoices", "Tax"])
    }

    @Test func theWholeWayIsForTheTooltip() {
        let names = SmartFilingFolderNames(of: [["{year}", "Tax"]], below: "/Users/me/Papers")
        #expect(names.name(of: ["{year}", "Tax"]).way == "{year} › Tax")
    }
}
