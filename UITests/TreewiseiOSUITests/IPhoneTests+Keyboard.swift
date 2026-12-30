import XCTest

/// Keys on an iPhone with a keyboard (ADR 0135).
extension IPhoneTests {
    /// Presses ⇧⌘N until the sheet asks a name, at most a few times: iOS builds the menus at
    /// the first key with ⌘, which the simulator then loses.
    @MainActor
    private func pressNewFolder(in app: XCUIApplication) -> Bool {
        let question = app.navigationBars["New Folder"]
        for _ in 0..<3 where !question.exists {
            app.typeKey("n", modifierFlags: [.command, .shift])
            _ = question.waitForExistence(timeout: 2)
        }
        return question.exists
    }

    /// The first screen shows no folder to make one in, and the question does not come later.
    @MainActor
    func testNewFoldersKeyAsksNothingOnTheFirstScreen() {
        let app = launch(state: UUID().uuidString)
        XCTAssertTrue(row("Notes.md", in: app).waitForExistence(timeout: 10))
        app.navigationBars["Documents"].buttons.firstMatch.tap()
        let work = sidebar(of: app).staticTexts["Work"]
        XCTAssertTrue(work.waitForExistence(timeout: 10), "the locations' screen")

        XCTAssertFalse(pressNewFolder(in: app), "no folder shows")

        work.tap()
        XCTAssertTrue(row("Report.txt", in: app).waitForExistence(timeout: 10))
        XCTAssertFalse(app.navigationBars["New Folder"].exists, "nor when one opens after it")
        // iOS 18 gives an iPhone's keyboard no keys of an app's menus.
        if #available(iOS 26.0, *) {
            XCTAssertTrue(pressNewFolder(in: app), "in a folder it asks")
        }
    }
}
