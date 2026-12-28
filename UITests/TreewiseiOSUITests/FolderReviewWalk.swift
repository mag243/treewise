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

    /// The bar's three offers in the folder of the year after (ADR 0211): empty, lacking
    /// folders, and holding one nearly named as last year's.
    @MainActor
    func reviewTemplateBar(in app: XCUIApplication, variant: String) {
        let before = makeHouseholdYear(in: "Archive", of: app).label
        let year = String((Int(before) ?? 0) + 1)
        addFolder(year, in: app)
        row(year, in: app).tap()
        let bar = app.staticTexts["templateBarText"].firstMatch
        XCTAssertTrue(bar.waitForExistence(timeout: 10))
        review(app, as: "bar-empty", variant: variant)
        app.buttons["Create Folders…"].firstMatch.tap()
        let cancel = app.buttons["Cancel"].firstMatch
        XCTAssertTrue(cancel.waitForExistence(timeout: 10))
        review(app, as: "bar-create", variant: variant)
        cancel.tap()
        addFolder("Bank", in: app)
        XCTAssertTrue(app.eventually { bar.exists && bar.label.contains("lacks") })
        review(app, as: "bar-missing", variant: variant)
        addFolder("Reciepts", in: app)
        XCTAssertTrue(app.eventually { bar.exists && bar.label.contains("looks like") })
        review(app, as: "bar-lookalike", variant: variant)
    }
}

extension IPadReviewTests {
    @MainActor
    func testFolders() throws {
        try eachReviewVariant { variant in
            let app = launch(state: UUID().uuidString)
            reviewFolders(in: app, variant: variant)
            app.terminate()
            let bars = launch(state: UUID().uuidString)
            reviewTemplateBar(in: bars, variant: variant)
            bars.terminate()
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
            let bars = launch(state: UUID().uuidString)
            reviewTemplateBar(in: bars, variant: variant)
            bars.terminate()
        }
    }
}
