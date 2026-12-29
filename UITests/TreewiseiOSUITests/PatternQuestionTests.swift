import XCTest

/// What Suggest Names asks once a folder's pattern was changed, on the iPad (ADR 0198, ADR
/// 0211): the template, or only this folder.
final class PatternQuestionTests: XCTestCase {
    private static let timeout: TimeInterval = 10

    override func setUp() async throws {
        continueAfterFailure = false
        await MainActor.run { XCUIDevice.shared.orientation = .landscapeLeft }
    }

    /// Changes the pattern of the folder Receipts, which follows the template's, and presses
    /// Save Folder Settings.
    @MainActor
    private func changedPattern() -> XCUIApplication {
        let app = launch(state: UUID().uuidString)
        sidebar(of: app).staticTexts["Documents"].tap()
        makeHouseholdYear(in: "Archive", of: app).tap()
        XCTAssertTrue(row("Receipts", in: app).waitForExistence(timeout: Self.timeout))
        row("Receipts", in: app).tap()
        openNames(in: app)
        XCTAssertTrue(app.staticTexts["from template “Household Year”"].firstMatch.exists)
        let pattern = app.textFields["pattern"].firstMatch
        pattern.tap()
        // Without Return: what shows is what is saved.
        pattern.typeText(" {year}")
        let save = app.buttons["Save Folder Settings"].firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: Self.timeout))
        save.tap()
        XCTAssertTrue(
            app.staticTexts["Template “Household Year”"].firstMatch.waitForExistence(
                timeout: Self.timeout), "it asks where to save the pattern")
        return app
    }

    @MainActor
    private func openNames(in app: XCUIApplication) {
        XCTAssertTrue(app.staticTexts["Folder is empty"].waitForExistence(timeout: Self.timeout))
        app.buttons["viewMenu"].firstMatch.tap()
        app.buttons["Suggest Names for Whole Folder…"].firstMatch.tap()
        XCTAssertTrue(
            app.textFields["pattern"].firstMatch.waitForExistence(timeout: Self.timeout))
    }

    @MainActor
    func testTheTemplateTakesThePattern() {
        let app = changedPattern()
        app.buttons["savePatternToTemplate"].firstMatch.tap()
        openNames(in: app)
        XCTAssertEqual(
            app.textFields["pattern"].firstMatch.value as? String, "Receipt {date} {text} {year}")
        XCTAssertTrue(
            app.staticTexts["from template “Household Year”"].firstMatch.exists,
            "the folder still follows the template, which has the pattern")
    }

    @MainActor
    func testOnlyThisFolderTakesThePattern() {
        let app = changedPattern()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Only this folder'"))
            .firstMatch.tap()
        app.buttons["savePatternOnlyHere"].firstMatch.tap()
        openNames(in: app)
        XCTAssertEqual(
            app.textFields["pattern"].firstMatch.value as? String, "Receipt {date} {text} {year}")
        XCTAssertFalse(app.staticTexts["from template “Household Year”"].firstMatch.exists)
    }
}
