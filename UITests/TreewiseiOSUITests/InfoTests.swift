import XCTest

/// Info on the iPad (ADR 0210): what a file is and where, what a folder's mark means, and
/// how many items are selected.
final class InfoTests: XCTestCase {
    private static let timeout: TimeInterval = 10

    override func setUp() async throws {
        continueAfterFailure = false
        await MainActor.run { XCUIDevice.shared.orientation = .landscapeLeft }
    }

    @MainActor
    private func openDocuments() -> XCUIApplication {
        let app = launch(state: UUID().uuidString)
        sidebar(of: app).staticTexts["Documents"].tap()
        XCTAssertTrue(row("Archive", in: app).waitForExistence(timeout: Self.timeout))
        return app
    }

    @MainActor
    private func openInfo(of name: String, in app: XCUIApplication) -> XCUIElement {
        row(name, in: app).press(forDuration: 1)
        let command = app.buttons["Info"].firstMatch
        XCTAssertTrue(command.waitForExistence(timeout: Self.timeout), "the item's menu")
        command.tap()
        let info = app.popovers.firstMatch
        XCTAssertTrue(info.waitForExistence(timeout: Self.timeout), "at the item")
        return info
    }

    @MainActor
    func testInfoSaysWhatAFileIsAndWhere() {
        let info = openInfo(of: "Budget.txt", in: openDocuments())
        XCTAssertTrue(info.navigationBars["Budget.txt"].exists)
        XCTAssertTrue(info.staticTexts["Size"].exists)
        XCTAssertTrue(
            info.staticTexts["Where, Documents"].exists, "its place, from the location down")
    }

    @MainActor
    func testInfoSaysWhatTheMarksOfFoldersMean() {
        let app = openDocuments()
        let year = makeHouseholdYear(in: "Archive", of: app)
        let info = openInfo(of: year.label, in: app)
        XCTAssertTrue(info.staticTexts["Household Year"].waitForExistence(timeout: Self.timeout))
        // A tap beside the popover closes it.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.98)).tap()
        XCTAssertTrue(app.eventually { !info.exists })

        year.tap()
        XCTAssertTrue(row("Receipts", in: app).waitForExistence(timeout: Self.timeout))
        let receipts = openInfo(of: "Receipts", in: app)
        XCTAssertTrue(
            receipts.staticTexts["Receipt {date} {text}"].waitForExistence(timeout: Self.timeout))
        XCTAssertTrue(receipts.staticTexts["from template “Household Year”"].exists)
    }

    @MainActor
    func testInfoCountsTheItemsSelected() {
        let app = openDocuments()
        app.buttons["Select"].firstMatch.tap()
        row("Budget.txt", in: app).tap()
        row("Notes.md", in: app).tap()
        app.buttons["Actions"].firstMatch.tap()
        app.buttons["Info"].firstMatch.tap()
        XCTAssertTrue(
            app.popovers.navigationBars["2 items"].waitForExistence(timeout: Self.timeout))
    }
}
