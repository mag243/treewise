import XCTest

/// Searching looked at on the iPad and the iPhone (ADR 0212): the bar as the field is tapped,
/// results from the subfolders, a filter that is on, and nothing found.
extension XCTestCase {
    @MainActor
    func reviewSearch(in app: XCUIApplication, variant: String) {
        let timeout: TimeInterval = 10
        XCTAssertTrue(row("Notes.md", in: app).waitForExistence(timeout: timeout))
        let field = app.searchFields.firstMatch
        // Where the toolbar has little room, iPadOS 26 and later show the field as a button.
        let button = app.navigationBars.buttons["Search"].firstMatch
        if !field.exists, button.exists { button.tap() }
        XCTAssertTrue(field.waitForExistence(timeout: timeout))
        field.tap()
        let checkbox = app.descendants(matching: .any)["searchSubfolders"].firstMatch
        let filters = app.buttons["searchFilters"].firstMatch
        XCTAssertTrue(app.eventually { checkbox.exists || filters.exists })
        review(app, as: "search-bar", variant: variant)
        let isNarrow = filters.exists
        (isNarrow ? app.buttons["Subfolders"].firstMatch : checkbox).tap()
        field.typeText("budget")
        XCTAssertTrue(app.staticTexts["2 results"].waitForExistence(timeout: timeout))
        review(app, as: "search-results", variant: variant)
        if isNarrow { filters.tap() }
        let kind = app.descendants(matching: .any)["searchKind"].firstMatch
        XCTAssertTrue(kind.waitForExistence(timeout: timeout))
        kind.tap()
        app.buttons["Document"].firstMatch.tap()
        if isNarrow {
            review(app, as: "search-filters", variant: variant)
            app.buttons["Done"].firstMatch.tap()
        }
        review(app, as: "search-filtered", variant: variant)
        field.tap()
        field.typeText("xyz")
        XCTAssertTrue(app.staticTexts["0 results"].waitForExistence(timeout: timeout))
        review(app, as: "search-nothing", variant: variant)
    }
}

extension IPadReviewTests {
    @MainActor
    func testSearch() throws {
        try eachReviewVariant { variant in
            let app = launch(state: UUID().uuidString)
            reviewSearch(in: app, variant: variant)
            app.terminate()
        }
    }
}

extension IPhoneReviewTests {
    @MainActor
    func testSearch() throws {
        try eachReviewVariant { variant in
            let app = launch(state: UUID().uuidString)
            reviewSearch(in: app, variant: variant)
            app.terminate()
        }
    }
}
