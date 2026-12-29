import XCTest

/// Searching in the subfolders on the iPad, with the Mac's bar (ADR 0202, ADR 0212).
final class SearchTests: XCTestCase {
    private static let timeout: TimeInterval = 10

    override func setUp() async throws {
        continueAfterFailure = false
        await MainActor.run { XCUIDevice.shared.orientation = .landscapeLeft }
    }

    /// Opens Documents and types `text` in its search field.
    @MainActor
    private func search(_ text: String, in app: XCUIApplication) {
        sidebar(of: app).staticTexts["Documents"].tap()
        XCTAssertTrue(row("Notes.md", in: app).waitForExistence(timeout: Self.timeout))
        let field = app.searchFields["Search in Documents"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: Self.timeout), "it names its folder")
        field.tap()
        if !text.isEmpty { field.typeText(text) }
    }

    /// Letters typed one after the other while results come in keep going to the field.
    @MainActor
    func testFindsAFileInASubfolderAndSaysWhichFolderItIsIn() {
        let app = launch(state: UUID().uuidString)
        search("bud", in: app)
        let subfolders = app.descendants(matching: .any)["searchSubfolders"].firstMatch
        XCTAssertTrue(subfolders.waitForExistence(timeout: Self.timeout), "the bar shows")
        XCTAssertEqual(app.staticTexts["searchCount"].firstMatch.label, "1 result")
        subfolders.tap()
        app.searchFields.firstMatch.typeText("get")
        XCTAssertEqual(app.searchFields.firstMatch.value as? String, "budget")
        XCTAssertTrue(app.staticTexts["2 results"].waitForExistence(timeout: Self.timeout))
        XCTAssertTrue(app.staticTexts["Projects"].firstMatch.exists, "its folder")
        XCTAssertTrue(app.staticTexts["This Folder"].firstMatch.exists)
        XCTAssertTrue(app.buttons["Folder"].firstMatch.exists, "the Folder column")
    }

    /// Through the list kept of it (ADR 0218), also in the app's next run.
    @MainActor
    func testACloudDriveIsSearchedThroughItsList() {
        let state = UUID().uuidString
        for run in 1...2 {
            let app = launch(state: state, cloudDrives: true)
            search("budget", in: app)
            let subfolders = app.descendants(matching: .any)["searchSubfolders"].firstMatch
            XCTAssertTrue(subfolders.waitForExistence(timeout: Self.timeout))
            if run == 1 { subfolders.tap() }
            XCTAssertTrue(app.staticTexts["2 results"].waitForExistence(timeout: Self.timeout))
            app.terminate()
        }
    }

    @MainActor
    func testTypingFollowsTheChoiceOfSubfolders() {
        let app = launch(state: UUID().uuidString)
        search("", in: app)
        let subfolders = app.descendants(matching: .any)["searchSubfolders"].firstMatch
        XCTAssertTrue(subfolders.waitForExistence(timeout: Self.timeout))
        subfolders.tap()
        app.searchFields.firstMatch.typeText("budget")
        XCTAssertTrue(app.staticTexts["2 results"].waitForExistence(timeout: Self.timeout))
    }

    @MainActor
    func testAFilterWorksWithoutTextAndClearTakesItAway() {
        let app = launch(state: UUID().uuidString)
        search("", in: app)
        let kind = app.buttons["searchKind"].firstMatch
        XCTAssertTrue(kind.waitForExistence(timeout: Self.timeout))
        kind.tap()
        app.buttons["Folder"].firstMatch.tap()
        XCTAssertTrue(app.eventually { !self.row("Notes.md", in: app).exists })
        XCTAssertTrue(row("Projects", in: app).exists)
        app.buttons["searchClear"].firstMatch.tap()
        XCTAssertTrue(row("Notes.md", in: app).waitForExistence(timeout: Self.timeout))
        app.collectionViews["folderTable"].coordinate(
            withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)
        ).tap()
        XCTAssertTrue(app.eventually { !kind.exists }, "the bar goes with the search left")
    }

    @MainActor
    func testShowInEnclosingFolderSelectsTheFileAndBackReturnsToTheResults() {
        let app = launch(state: UUID().uuidString)
        search("budget", in: app)
        app.descendants(matching: .any)["searchSubfolders"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["2 results"].waitForExistence(timeout: Self.timeout))
        app.staticTexts["Projects"].firstMatch.press(forDuration: 1)
        let show = app.buttons["Show in Enclosing Folder"].firstMatch
        XCTAssertTrue(show.waitForExistence(timeout: Self.timeout))
        show.tap()
        XCTAssertTrue(app.navigationBars["Projects"].waitForExistence(timeout: Self.timeout))
        let file = app.cells.containing(.staticText, identifier: "Budget.txt").firstMatch
        XCTAssertTrue(app.eventually { file.isSelected }, "the file is selected")
        app.buttons["Back"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["2 results"].waitForExistence(timeout: Self.timeout))
        XCTAssertEqual(app.searchFields.firstMatch.value as? String, "budget")
    }
}
