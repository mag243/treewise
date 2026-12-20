import Testing
import TreewiseCore

/// A year's folder that is missing is proposed only where a template has it (ADR 0185).
@Suite struct SmartFilingTemplateRuleTests {
    private let templates = [
        FolderTemplate(
            id: "year", name: "Year",
            root: FolderTree(
                name: "{year}",
                folders: [
                    FolderTree(name: "Salary"),
                    FolderTree(name: "Tax {year}", folders: [FolderTree(name: "Letters")]),
                ])),
        FolderTemplate(
            id: "client", name: "Client",
            root: FolderTree(name: "Client", folders: [FolderTree(name: "Quotes")])),
    ]

    @Test(arguments: [
        (["2027", "Salary"], true), (["2027", "salary"], true), (["2027"], true),
        (["Home", "2027", "Tax 2027", "Letters"], true), (["2027", "Tax 2026"], false),
        (["2027", "Insurance"], false), (["Client", "Quotes"], false),
    ])
    func aYearsFolderIsProposedWhereATemplateHasIt(path: [String], isThere: Bool) {
        #expect(SmartFilingTemplateRule.has(path, of: 2027, in: templates) == isThere)
    }

    @Test func withoutAYearOrATemplateNoFolderIsMade() {
        #expect(!SmartFilingTemplateRule.has(["Salary"], of: nil, in: templates))
        #expect(!SmartFilingTemplateRule.has(["2027", "Salary"], of: 2027, in: []))
    }
}
