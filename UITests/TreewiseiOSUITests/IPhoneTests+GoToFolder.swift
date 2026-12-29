import XCTest

/// Go to Folder and Home on the iPhone (ADR 0213): the row at the bottom of a folder, the
/// sheet over it, and the field on the first screen. The fixture's Work holds Photos.
extension IPhoneTests {
    private static let wait: TimeInterval = 10

    @MainActor
    private func openDocuments() -> XCUIApplication {
        let app = launch(state: UUID().uuidString)
        XCTAssertTrue(row("Notes.md", in: app).waitForExistence(timeout: Self.wait))
        return app
    }

    @MainActor
    func testHomeShowsTheFirstScreen() {
        let app = openDocuments()
        app.toolbars.buttons["home"].firstMatch.tap()
        XCTAssertTrue(
            sidebar(of: app).staticTexts["Work"].waitForExistence(timeout: Self.wait))
    }

    @MainActor
    func testGoToFolderOpensAFolderOfAnotherLocation() {
        let app = openDocuments()
        app.toolbars.buttons["goToFolder"].firstMatch.tap()
        let field = app.textFields["goToFolderField"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: Self.wait), "the sheet opens")
        field.typeText("pho wo")
        let photos = app.buttons["goToFolder-Photos"].firstMatch
        XCTAssertTrue(photos.waitForExistence(timeout: Self.wait))
        XCTAssertTrue(app.staticTexts["Other Folders"].exists)
        photos.tap()
        XCTAssertTrue(app.navigationBars["Photos"].waitForExistence(timeout: Self.wait))
    }

    @MainActor
    func testCancelLeavesTheFolderAndTheMenuOpensGoToFolderToo() {
        let app = openDocuments()
        app.buttons["moreMenu"].firstMatch.tap()
        app.buttons["Go to Folder…"].firstMatch.tap()
        let sheet = app.navigationBars["Go to Folder"]
        XCTAssertTrue(sheet.waitForExistence(timeout: Self.wait))
        sheet.buttons["Cancel"].tap()
        XCTAssertTrue(app.eventually { !sheet.exists })
        XCTAssertTrue(row("Notes.md", in: app).exists)
    }

    @MainActor
    func testTheFirstScreensFieldOpensARecentFolderWithReturn() {
        let app = openDocuments()
        row("Projects", in: app).tap()
        XCTAssertTrue(row("Budget.txt", in: app).waitForExistence(timeout: Self.wait))
        app.toolbars.buttons["home"].firstMatch.tap()
        sidebar(of: app).staticTexts["Work"].firstMatch.tap()
        XCTAssertTrue(row("Report.txt", in: app).waitForExistence(timeout: Self.wait))
        app.toolbars.buttons["home"].firstMatch.tap()
        let field = app.textFields["goToFolderField"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: Self.wait))
        field.tap()
        XCTAssertTrue(app.staticTexts["Recent"].waitForExistence(timeout: Self.wait))
        field.typeText("proj\n")
        XCTAssertTrue(app.navigationBars["Projects"].waitForExistence(timeout: Self.wait))
    }

    @MainActor
    func testAFileCutPastesInAFolderGoneTo() {
        let app = openDocuments()
        row("Notes.md", in: app).press(forDuration: 1)
        app.buttons["Cut"].firstMatch.tap()
        XCTAssertTrue(
            app.toolbars.buttons["pasteBar"].firstMatch.waitForExistence(timeout: Self.wait))
        app.toolbars.buttons["goToFolder"].firstMatch.tap()
        let field = app.textFields["goToFolderField"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: Self.wait))
        field.typeText("photos")
        app.buttons["goToFolder-Photos"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Photos"].waitForExistence(timeout: Self.wait))
        app.toolbars.buttons["pasteBar"].firstMatch.tap()
        XCTAssertTrue(row("Notes.md", in: app).waitForExistence(timeout: Self.wait))
    }

    @MainActor
    func testASearchGoesOnInGoToFolderWithWhatWasTyped() {
        let app = openDocuments()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: Self.wait))
        search.tap()
        search.typeText("photos")
        let goOn = app.buttons["searchGoesOn"].firstMatch
        XCTAssertTrue(goOn.waitForExistence(timeout: Self.wait), "nothing here has that name")
        XCTAssertEqual(goOn.label, "Go to Folder “photos”…")
        // The line rises with the keyboard, and all of it stands above it, also for VoiceOver.
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(
            app.eventually { !keyboard.exists || goOn.frame.maxY <= keyboard.frame.minY },
            "above the keyboard")
        goOn.tap()
        let photos = app.buttons["goToFolder-Photos"].firstMatch
        XCTAssertTrue(photos.waitForExistence(timeout: Self.wait))
        photos.tap()
        XCTAssertTrue(app.navigationBars["Photos"].waitForExistence(timeout: Self.wait))
    }
}
