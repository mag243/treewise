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
        #expect((SmartFilingTemplateRule.folder(path, of: 2027, in: templates) != nil) == isThere)
    }

    @Test func theFolderATemplateMakesKeepsItsNameSettings() {
        let names = FolderNameSettings(
            enabledModules: ["patterns"], moduleOrder: [], patterns: ["patterns": "Scan {seq}"])
        let templates = [
            FolderTemplate(
                id: "plain", name: "Plain",
                root: FolderTree(name: "{year}", folders: [FolderTree(name: "Other")])),
            FolderTemplate(
                id: "scans", name: "Scans",
                root: FolderTree(
                    name: "{year}", folders: [FolderTree(name: "Scans", names: names)])),
            FolderTemplate(
                id: "later", name: "Later",
                root: FolderTree(name: "{year}", folders: [FolderTree(name: "Scans")])),
        ]
        let folder = SmartFilingTemplateRule.folder(
            ["Home", "2027", "scans"], of: 2027, in: templates)
        #expect(folder?.names == names)
        #expect(
            SmartFilingTemplateRule.folder(["2027", "Letters"], of: 2027, in: templates) == nil)
    }

    @Test func withoutAYearOrATemplateNoFolderIsMade() {
        #expect(SmartFilingTemplateRule.folder(["Salary"], of: nil, in: templates) == nil)
        #expect(SmartFilingTemplateRule.folder(["2027", "Salary"], of: 2027, in: []) == nil)
    }
}
