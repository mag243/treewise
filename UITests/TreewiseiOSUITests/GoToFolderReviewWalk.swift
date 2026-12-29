import XCTest

/// Go to Folder looked at on the iPad and the iPhone (ADR 0213): the row at the bottom, after
/// a copy too, the sheet or the sidebar's field, folders found and none found.
extension XCTestCase {
    @MainActor
    func reviewGoToFolder(in app: XCUIApplication, variant: String) {
        let timeout: TimeInterval = 10
        XCTAssertTrue(row("Notes.md", in: app).waitForExistence(timeout: timeout))
        review(app, as: "go-folder", variant: variant)
        let button = app.toolbars.buttons["goToFolder"].firstMatch
        let field = app.textFields["goToFolderField"].firstMatch
        if button.exists {
            row("Notes.md", in: app).press(forDuration: 1)
            app.buttons["Copy"].firstMatch.tap()
            let paste = app.toolbars.buttons["pasteBar"].firstMatch
            XCTAssertTrue(paste.waitForExistence(timeout: timeout))
            review(app, as: "go-paste", variant: variant)
            app.toolbars.buttons["home"].firstMatch.tap()
            XCTAssertTrue(field.waitForExistence(timeout: timeout))
            review(app, as: "go-home", variant: variant)
        }
        field.tap()
        review(app, as: "go-start", variant: variant)
        field.typeText("pho")
        XCTAssertTrue(
            app.buttons["goToFolder-Photos"].firstMatch.waitForExistence(timeout: timeout))
        review(app, as: "go-found", variant: variant)
        field.typeText("xyz")
        XCTAssertTrue(app.staticTexts["No folder for “phoxyz”"].waitForExistence(timeout: timeout))
        review(app, as: "go-nothing", variant: variant)
        app.buttons["Cancel"].firstMatch.tap()
        XCTAssertTrue(app.eventually { !app.staticTexts["No folder for “phoxyz”"].exists })
        guard button.exists == false, app.buttons["moreMenu"].firstMatch.exists == false
        else { return }
        sidebar(of: app).staticTexts["Documents"].firstMatch.tap()
        XCTAssertTrue(row("Notes.md", in: app).waitForExistence(timeout: timeout))
    }
}

extension IPadReviewTests {
    @MainActor
    func testGoToFolder() throws {
        try eachReviewVariant { variant in
            let app = launch(state: UUID().uuidString)
            reviewGoToFolder(in: app, variant: variant)
            app.terminate()
        }
    }
}

extension IPhoneReviewTests {
    @MainActor
    func testGoToFolder() throws {
        try eachReviewVariant { variant in
            let app = launch(state: UUID().uuidString)
            reviewGoToFolder(in: app, variant: variant)
            app.terminate()
        }
    }
}
