import XCTest

/// A window that shows a sheet takes no new tab and is not put beside
/// another until the sheet is answered, as on every Mac; a new tab then
/// crashed Treewise. A new window of its own still opens.
extension LaunchTests {
    @MainActor
    func testCommandTWhileASheetShowsKeepsTreewiseRunning() throws {
        let app = try launchWithASheet()
        app.typeKey("t", modifierFlags: .command)
        try expectRunningWithTheSheet(app)
    }

    @MainActor
    func testCommandNWhileASheetShowsOpensAWindowOfItsOwn() throws {
        let app = try launchWithASheet()
        app.typeKey("n", modifierFlags: .command)
        XCTAssertTrue(
            app.windows.element(boundBy: 1).appeared(timeout: Self.launchTimeout),
            "a new window opens, as on every Mac")
        // The sheet is on the window it was opened in, whichever window is in front now.
        XCTAssertEqual(
            app.windows.containing(.sheet, identifier: nil).count, 1,
            "and the sheet still waits for an answer")
    }

    @MainActor
    func testWindowBesideWhileASheetShowsKeepsTreewiseRunning() throws {
        let app = try launchWithASheet()
        app.typeKey("n", modifierFlags: [.command, .option])
        try expectRunningWithTheSheet(app)
    }

    /// Starts Treewise and opens the sheet that chooses where a file moves to.
    @MainActor
    private func launchWithASheet() throws -> XCUIApplication {
        let app = try launchApp()
        let notes = app.tables.staticTexts["Notes.md"]
        XCTAssertTrue(notes.appeared(timeout: Self.launchTimeout))
        notes.rightClick()
        app.tables.menus.submenuItem("Choose Folder…", in: "Move to").firstMatch.click()
        XCTAssertTrue(
            app.sheets.firstMatch.appeared(timeout: Self.launchTimeout), "the sheet opens")
        return app
    }

    @MainActor
    private func expectRunningWithTheSheet(_ app: XCUIApplication) throws {
        XCTAssertTrue(
            app.sheets.firstMatch.appeared(timeout: Self.launchTimeout),
            "the sheet still waits for an answer")
        XCTAssertEqual(app.state, .runningForeground, "and Treewise keeps running")
        XCTAssertEqual(app.windows.count, 1, "without a new tab or window")
    }
}
