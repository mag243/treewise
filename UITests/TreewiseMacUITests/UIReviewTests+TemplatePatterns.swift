import XCTest

/// The UI review's walk through a template's name patterns (ADR 0198): the pattern edited in
/// Settings, and what is asked before a changed one is kept, for a folder that follows the
/// template and for one made by hand.
extension UIReviewTests {
    @MainActor
    func testTemplatePatterns() throws {
        try eachAppearance(templatePatterns)
    }

    @MainActor
    private func templatePatterns(appearance: String?) throws {
        try writeYears(in: "Administration", folders: ["Tax", "Receipts", "Insurance"])
        try writeYears(in: "Ledger", folders: ["Tax"])
        let app = try launch(appearance: appearance)
        startTrials(in: app)
        let window = app.windows.firstMatch
        app.go(to: "Administration", timeout: Self.timeout)
        followHouseholdYear(in: window)
        editInSettings(in: app, appearance: appearance)
        app.go(to: "2026/Tax", timeout: Self.timeout)
        askBeforeKeeping(in: app, as: "templates-question-template", appearance: appearance)
        app.go(to: "../../../Ledger/2026/Tax", timeout: Self.timeout)
        askBeforeKeeping(in: app, as: "templates-question-years", appearance: appearance)
    }

    /// Years made by hand in `parent`, each with `folders`, and three files in the last Tax.
    private func writeYears(in parent: String, folders: [String]) throws {
        let parent = try XCTUnwrap(root).appendingPathComponent(parent)
        for year in 2021...2026 {
            for folder in folders {
                try FileManager.default.createDirectory(
                    at: parent.appendingPathComponent("\(year)/\(folder)"),
                    withIntermediateDirectories: true)
            }
        }
        for day in 1...3 {
            try Data("Bank".utf8).write(
                to: parent.appendingPathComponent("2026/Tax/2026-01-0\(day) Bank.txt"))
        }
    }

    /// Lets every year that fits follow the template.
    @MainActor
    private func followHouseholdYear(in window: XCUIElement) {
        let year = window.tables.staticTexts["2026"]
        XCTAssertTrue(year.waitForExistence(timeout: Self.timeout))
        press(year, in: window.scrollViews.firstMatch, .rightClick)
        let templates = window.tables.menus.submenuItem("Follow Template", in: "Folder Structure")
        press(templates, .hover)
        press(templates.menuItems["Household Year…"])
        let sheet = window.sheets.firstMatch
        XCTAssertTrue(sheet.buttons["followTemplate"].waitForExistence(timeout: Self.timeout))
        press(sheet.checkBoxes["checkAllFolders"])
        press(sheet.buttons["followTemplate"])
    }

    /// Settings' Templates tab with the pattern of the template's Tax, and while it is edited.
    @MainActor
    private func editInSettings(in app: XCUIApplication, appearance: String?) {
        app.typeKey(",", modifierFlags: .command)
        let settings = app.windows[Self.settingsWindow]
        open("Templates", in: settings)
        func field(_ name: String, in list: XCUIElement) -> XCUIElement {
            list.textFields.matching(NSPredicate(format: "value == %@", name)).firstMatch
        }
        let year = field("Household Year", in: settings.tables["templatesList"])
        XCTAssertTrue(year.waitForExistence(timeout: Self.timeout))
        press(year)
        let tax = field("Tax", in: settings.outlines["templateTreeEditor"])
        XCTAssertTrue(tax.waitForExistence(timeout: Self.timeout))
        press(tax)
        settleScreen()
        review(
            settings, as: "settings-template-pattern", appearance: appearance, isSettingsPane: true)
        press(settings.buttons["editTemplatePattern"])
        settleScreen()
        review(
            settings, as: "settings-template-pattern-edited", appearance: appearance,
            isSettingsPane: true)
        press(settings.buttons["cancelTemplatePattern"])
        settings.typeKey("w", modifierFlags: .command)
    }

    /// Changes the pattern of the folder shown and asks to keep it; Cancel leaves it.
    @MainActor
    private func askBeforeKeeping(in app: XCUIApplication, as name: String, appearance: String?) {
        let overview = openOverview(in: app)
        // The header closes to one line once the folder has its add-ons.
        let header = overview.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Add-ons:'"))
            .firstMatch
        if header.waitForExistence(timeout: 2) { press(header) }
        let change = overview.links["Change"].firstMatch
        XCTAssertTrue(change.waitForExistence(timeout: Self.timeout), "the pattern can change")
        press(change)
        let pattern = overview.textFields.firstMatch
        XCTAssertTrue(pattern.waitForExistence(timeout: Self.timeout))
        press(pattern)
        pattern.typeKey(.leftArrow, modifierFlags: .command)
        pattern.typeText("a ")
        pattern.typeKey(.return, modifierFlags: [])
        press(overview.buttons["Save Folder Settings"].firstMatch)
        let question = overview.sheets.firstMatch
        XCTAssertTrue(question.waitForExistence(timeout: Self.timeout), "it asks first")
        settleScreen()
        review(overview, as: name, appearance: appearance)
        press(question.buttons["Cancel"])
        press(overview.buttons["Cancel"].firstMatch)
    }
}
