import XCTest

/// Clearing folder settings, which asks first (ADR 0072). The app keeps the folder settings
/// of a UI test apart from the user's, so the test may clear them.
extension LaunchTests {
    private static let typedPattern = "Trip {seq}"

    @MainActor
    func testClearingFolderSettingsForgetsTheFoldersPattern() throws {
        _ = try makeHolidayFolder()
        let app = try launchApp()
        let review = try openReview(of: Self.oddName, in: app)
        usePattern(Self.typedPattern, in: review)
        XCTAssertTrue(
            proposal(beginningWith: "Trip ", in: review).appeared(
                timeout: Self.launchTimeout), "the typed pattern proposes the name")
        // Cancel would keep nothing of the pattern typed (ADR 0176).
        review.buttons["Save for This Folder"].firstMatch.click()

        clearFolderSettings(in: app)

        let row = app.tables.staticTexts[Self.oddName]
        XCTAssertTrue(row.appeared(timeout: Self.launchTimeout), "the folder shows")
        row.rightClick()
        app.tables.menus.submenuItem("For Selection…", in: "Suggest Names").click()
        let again = app.windows.matching(NSPredicate(format: "title BEGINSWITH 'Suggest Names'"))
            .firstMatch
        XCTAssertTrue(
            proposal(containing: "Holiday - Lighthouse", in: again).appeared(
                timeout: Self.launchTimeout), "the folder's own pattern is recognized again")
        XCTAssertFalse(proposal(beginningWith: "Trip ", in: again).exists, "the typed one is gone")
    }

    /// Clears the folder settings in Settings > Names: Cancel first, then Clear.
    @MainActor
    private func clearFolderSettings(in app: XCUIApplication) {
        app.typeKey(",", modifierFlags: .command)
        let settings = app.windows[Self.settingsWindow]
        let names = settings.toolbars.buttons["Names"]
        XCTAssertTrue(names.appeared(timeout: Self.launchTimeout))
        names.click()
        let clear = settings.buttons["Clear Folder Settings…"]
        XCTAssertTrue(clear.appeared(timeout: Self.launchTimeout), "the button shows")
        clear.click()
        // In the sheet: on a Mac with a Touch Bar, that repeats the buttons of the question.
        let question = settings.sheets.firstMatch
        let confirm = question.buttons["Clear Folder Settings"]
        XCTAssertTrue(confirm.appeared(timeout: Self.launchTimeout), "it asks first")
        question.buttons["Cancel"].click()
        XCTAssertTrue(
            confirm.disappeared(timeout: Self.launchTimeout), "Cancel closes the question")
        clear.click()
        XCTAssertTrue(confirm.appeared(timeout: Self.launchTimeout))
        confirm.click()
        XCTAssertTrue(confirm.disappeared(timeout: Self.launchTimeout), "it is cleared")
        settings.typeKey("w", modifierFlags: .command)
    }

    @MainActor
    private func proposal(beginningWith start: String, in review: XCUIElement) -> XCUIElement {
        review.textFields.matching(NSPredicate(format: "value BEGINSWITH %@", start)).firstMatch
    }

    @MainActor
    private func proposal(containing text: String, in review: XCUIElement) -> XCUIElement {
        review.textFields.matching(NSPredicate(format: "value CONTAINS %@", text)).firstMatch
    }
}
