import XCTest

/// The iPhone Duo (ADR 0133), on the pinned Duo by `tools/build.sh iosuitest --duo`; the
/// iPads' and the iPhone's runs skip it. The tests see the outer display: the simulator starts
/// folded shut, and `tools/build.sh duo close` folds it shut again (ADR 0145). It is also the
/// one iPhone the UI tests run on iOS 27.
final class DuoTests: XCTestCase {
    private static let timeout: TimeInterval = 10
    /// How long the keyboard has to come up with a menu, which it does as the menu opens.
    private static let keyboardTimeout: TimeInterval = 3

    override func setUp() {
        continueAfterFailure = false
    }

    /// The outer display's width is compact, so it shows the iPhone's layout (ADR 0132).
    @MainActor
    func testTheOuterDisplayShowsTheIPhonesLayout() {
        let app = launch(state: UUID().uuidString)
        XCTAssertTrue(row("Notes.md", in: app).waitForExistence(timeout: Self.timeout))

        XCTAssertTrue(app.buttons["moreMenu"].firstMatch.exists, "the one menu")
        XCTAssertFalse(sidebar(of: app).exists, "no sidebar beside the folder")
    }

    /// A file's context menu leaves the keyboard down: on iOS 27 a menu brings up the input
    /// view of the first responder, the list, which is the keyboard unless the list has one
    /// of its own.
    @MainActor
    func testAContextMenuLeavesTheKeyboardDown() {
        let app = launch(state: UUID().uuidString)
        let notes = row("Notes.md", in: app)
        XCTAssertTrue(notes.waitForExistence(timeout: Self.timeout))

        notes.press(forDuration: 1)
        XCTAssertTrue(
            app.buttons["Rename"].firstMatch.waitForExistence(timeout: Self.timeout), "the menu")
        XCTAssertFalse(
            app.keyboards.firstMatch.waitForExistence(timeout: Self.keyboardTimeout),
            "no keyboard with the menu")
    }

    /// The keyword bar above a template folder's name (ADR 0157), on the outer display's narrow width: { } Keyword writes a brace,
    /// a chip its keyword.
    @MainActor
    func testTheKeywordBarWritesAFieldInAFoldersName() {
        let app = launch(state: UUID().uuidString)
        XCTAssertTrue(row("Notes.md", in: app).waitForExistence(timeout: Self.timeout))
        // Back to the locations, where the gear is; on iOS 27 the bar holds the back button
        // apart from the navigation bar.
        app.buttons["BackButton"].firstMatch.tap()
        app.buttons["settings"].firstMatch.tap()
        app.buttons["Templates"].firstMatch.tap()
        let template = app.staticTexts["Household Year"].firstMatch
        XCTAssertTrue(template.waitForExistence(timeout: Self.timeout))
        template.tap()
        let receipts = templateFolder("Receipts", in: app)
        XCTAssertTrue(receipts.waitForExistence(timeout: Self.timeout))
        receipts.tap()
        let name = app.textFields["templateFolderName"]
        XCTAssertTrue(name.waitForExistence(timeout: Self.timeout))
        name.tap()
        name.typeText(" ")
        let start = app.buttons["keyword start"]
        XCTAssertTrue(
            start.waitForExistence(timeout: Self.timeout), "the bar is above the keyboard")
        start.tap()
        let year = app.buttons["keyword {year}"]
        XCTAssertTrue(year.waitForExistence(timeout: Self.timeout), "the fields are chips")
        year.tap()
        XCTAssertEqual(name.value as? String, "Receipts {year}")
    }
}
