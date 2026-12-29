import XCTest

/// Searching in the subfolders on the iPhone: This Folder | Subfolders and the sheet with the
/// filters (ADR 0212).
extension IPhoneTests {
    private static let wait: TimeInterval = 10

    @MainActor
    private func openSearch(typing text: String) -> XCUIApplication {
        let app = launch(state: UUID().uuidString)
        XCTAssertTrue(row("Notes.md", in: app).waitForExistence(timeout: Self.wait))
        let field = app.searchFields.firstMatch
        if !field.exists { app.swipeDown() }
        XCTAssertTrue(field.waitForExistence(timeout: Self.wait))
        field.tap()
        if !text.isEmpty { field.typeText(text) }
        return app
    }

    @MainActor
    func testAResultInASubfolderSaysItsFolderAndBackReturnsToTheResults() {
        let app = openSearch(typing: "budget")
        let subfolders = app.buttons["Subfolders"].firstMatch
        XCTAssertTrue(subfolders.waitForExistence(timeout: Self.wait), "the bar shows")
        subfolders.tap()
        XCTAssertTrue(app.staticTexts["2 results"].waitForExistence(timeout: Self.wait))
        app.staticTexts["Projects"].firstMatch.press(forDuration: 1)
        let show = app.buttons["Show in Enclosing Folder"].firstMatch
        XCTAssertTrue(show.waitForExistence(timeout: Self.wait))
        show.tap()
        XCTAssertTrue(app.navigationBars["Projects"].waitForExistence(timeout: Self.wait))
        let back = app.buttons["backToSearch"].firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: Self.wait), "Back in the folder's place")
        back.tap()
        XCTAssertTrue(app.staticTexts["2 results"].waitForExistence(timeout: Self.wait))
    }

    @MainActor
    func testFiltersOpensASheetAndSaysHowManyAreOn() {
        let app = openSearch(typing: "")
        let filters = app.buttons["searchFilters"].firstMatch
        XCTAssertTrue(filters.waitForExistence(timeout: Self.wait))
        filters.tap()
        let kind = app.descendants(matching: .any)["searchKind"].firstMatch
        XCTAssertTrue(kind.waitForExistence(timeout: Self.wait), "the sheet opens")
        kind.tap()
        app.buttons["Folder"].firstMatch.tap()
        app.buttons["Done"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Filters (1)"].waitForExistence(timeout: Self.wait))
        XCTAssertFalse(row("Notes.md", in: app).exists)
        XCTAssertTrue(row("Projects", in: app).exists)
    }

    /// Cancel, or on iOS 26 and later the cross beside the field, ends the search whole.
    @MainActor
    func testCancelTakesAwayTheFiltersToo() {
        let app = openSearch(typing: "")
        app.buttons["searchFilters"].firstMatch.tap()
        let kind = app.descendants(matching: .any)["searchKind"].firstMatch
        XCTAssertTrue(kind.waitForExistence(timeout: Self.wait))
        kind.tap()
        app.buttons["Folder"].firstMatch.tap()
        app.buttons["Done"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Filters (1)"].waitForExistence(timeout: Self.wait))
        app.buttons.matching(NSPredicate(format: "label IN {'Cancel', 'Close', 'close'}"))
            .firstMatch.tap()
        XCTAssertTrue(row("Notes.md", in: app).waitForExistence(timeout: Self.wait))
        XCTAssertTrue(app.eventually { !app.buttons["searchFilters"].exists }, "the bar goes")
    }

    /// A folder in the cloud takes a while to read; who types a search meanwhile goes on.
    @MainActor
    func testTheSearchFieldKeepsTheKeyboardAsTheFolderIsRead() {
        let app = launch(state: UUID().uuidString, slowFolder: "Projects")
        XCTAssertTrue(row("Projects", in: app).waitForExistence(timeout: Self.wait))
        row("Projects", in: app).tap()
        XCTAssertTrue(app.navigationBars["Projects"].waitForExistence(timeout: Self.wait))
        app.searchFields.firstMatch.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: Self.wait), "it opens")
        XCTAssertFalse(row("Budget.txt", in: app).exists, "still reading")
        XCTAssertTrue(row("Budget.txt", in: app).waitForExistence(timeout: Self.wait))
        app.searchFields.firstMatch.typeText("bud")
        XCTAssertEqual(app.searchFields.firstMatch.value as? String, "bud")
        XCTAssertTrue(app.keyboards.firstMatch.exists, "the keyboard stays")
    }
}
