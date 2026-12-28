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

    /// The question after a folder's pattern was changed in Suggest Names (ADR 0211),
    /// in Receipts, which follows the template's.
    @MainActor
    func reviewPatternQuestion(in app: XCUIApplication, variant: String) {
        makeHouseholdYear(in: "Archive", of: app).tap()
        let receipts = row("Receipts", in: app)
        XCTAssertTrue(receipts.waitForExistence(timeout: 10))
        receipts.tap()
        XCTAssertTrue(app.staticTexts["Folder is empty"].waitForExistence(timeout: 10))
        let more = app.buttons["moreMenu"].firstMatch
        (more.exists ? more : app.buttons["viewMenu"].firstMatch).tap()
        app.buttons["Suggest Names for Whole Folder…"].firstMatch.tap()
        let pattern = app.textFields["pattern"].firstMatch
        XCTAssertTrue(pattern.waitForExistence(timeout: 10))
        pattern.tap()
        // A tap may land in the middle of a field's braces, so it is typed anew.
        pattern.buttons["Clear text"].tap()
        pattern.typeText("Receipt {date} {year}\n")
        let save = app.buttons["Save Folder Settings"].firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 10))
        save.tap()
        XCTAssertTrue(
            app.buttons["savePatternToTemplate"].firstMatch.waitForExistence(timeout: 10))
        review(app, as: "pattern-question", variant: variant)
    }

    /// Follow Template ▸ on a year's folder with one beside it that fits too, and its sheet
    /// (ADR 0199).
    @MainActor
    func reviewFollowTemplate(in app: XCUIApplication, variant: String) throws {
        let year = makeHouseholdYear(in: "Archive", of: app).label
        XCTAssertTrue(app.eventually { !(self.row(year, in: app).value as? String ?? "").isEmpty })
        stopFollowing(year, in: app)
        let next = try makeNextYear(after: year, in: app)
        openFollowTemplate(of: year, in: app)
        review(app, as: "follow-menu", variant: variant)
        app.buttons["Household Year…"].firstMatch.tap()
        let beside = app.buttons[next].firstMatch
        XCTAssertTrue(beside.waitForExistence(timeout: 10))
        beside.tap()
        review(app, as: "follow", variant: variant)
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

    @MainActor
    func testFollowing() throws {
        try eachReviewVariant { variant in
            let names = launch(state: UUID().uuidString)
            reviewPatternQuestion(in: names, variant: variant)
            names.terminate()
            let following = launch(state: UUID().uuidString)
            try reviewFollowTemplate(in: following, variant: variant)
            following.terminate()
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

    @MainActor
    func testFollowing() throws {
        try eachReviewVariant { variant in
            let names = launch(state: UUID().uuidString)
            reviewPatternQuestion(in: names, variant: variant)
            names.terminate()
            let following = launch(state: UUID().uuidString)
            try reviewFollowTemplate(in: following, variant: variant)
            following.terminate()
        }
    }
}
