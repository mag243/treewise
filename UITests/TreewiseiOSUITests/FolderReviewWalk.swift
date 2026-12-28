import XCTest

/// Folders made from a template, looked at on the iPad and the iPhone (ADR 0210): the marks in
/// the list, and Info on a folder that follows the template and on one with its pattern.
extension XCTestCase {
    @MainActor
    func reviewFolders(in app: XCUIApplication, variant: String) {
        let timeout: TimeInterval = 10
        let year = makeHouseholdYear(in: "Archive", of: app)
        XCTAssertTrue(app.eventually { (year.value as? String)?.isEmpty == false })
        review(app, as: "marks", variant: variant)
        year.tap()
        let receipts = row("Receipts", in: app)
        XCTAssertTrue(receipts.waitForExistence(timeout: timeout))
        review(app, as: "marks-in-year", variant: variant)
        receipts.press(forDuration: 1)
        let info = app.buttons["Info"].firstMatch
        XCTAssertTrue(info.waitForExistence(timeout: timeout))
        info.tap()
        XCTAssertTrue(
            app.staticTexts["from template “Household Year”"].waitForExistence(timeout: timeout))
        review(app, as: "info", variant: variant)
    }
}

extension IPadReviewTests {
    @MainActor
    func testFolders() throws {
        try eachReviewVariant { variant in
            let app = launch(state: UUID().uuidString)
            reviewFolders(in: app, variant: variant)
            app.terminate()
        }
    }
}

extension IPhoneReviewTests {
    @MainActor
    func testFolders() throws {
        try eachReviewVariant { variant in
            let app = launch(state: UUID().uuidString)
            reviewFolders(in: app, variant: variant)
            app.terminate()
        }
    }
}
