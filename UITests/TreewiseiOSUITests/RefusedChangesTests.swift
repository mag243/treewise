import XCTest

/// What the iPad says when a change is refused or fails: a template's name or folder, and a
/// template's folders that cannot be made.
final class RefusedChangesTests: XCTestCase {
    private static let timeout: TimeInterval = 10

    override func setUp() async throws {
        continueAfterFailure = false
        await MainActor.run { XCUIDevice.shared.orientation = .landscapeLeft }
    }

    /// Settings' Templates tab, with the fixture's template.
    @MainActor
    private func openTemplates() -> XCUIApplication {
        let app = launch(state: UUID().uuidString)
        XCTAssertTrue(
            sidebar(of: app).staticTexts["Documents"].waitForExistence(timeout: Self.timeout))
        openTemplatesTab(in: app)
        XCTAssertTrue(
            app.staticTexts["Household Year"].firstMatch.waitForExistence(timeout: Self.timeout))
        return app
    }

    /// Shows the text of the alert and closes it.
    @MainActor
    private func confirmAlert(_ text: String, in app: XCUIApplication) {
        let alert = app.alerts[text].firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: Self.timeout), "it says why: \(text)")
        alert.buttons["OK"].tap()
        XCTAssertTrue(app.eventually { !alert.exists })
    }

    /// Edit Folder keeps the name typed when the template does not take it.
    @MainActor
    func testEditFolderSaysWhyANameIsNotTaken() {
        let app = openTemplates()
        app.staticTexts["Household Year"].firstMatch.tap()
        let receipts = templateFolder("Receipts", in: app)
        XCTAssertTrue(receipts.waitForExistence(timeout: Self.timeout))
        receipts.tap()
        let name = app.textFields["templateFolderName"]
        XCTAssertTrue(name.waitForExistence(timeout: Self.timeout))
        name.tap()
        // The simulator now and then loses the first key after a tap; an empty field reads its
        // placeholder.
        for _ in 0..<12 where name.value as? String != "Name" {
            name.typeText(XCUIKeyboardKey.delete.rawValue)
        }
        name.typeText("Tax")
        XCTAssertEqual(name.value as? String, "Tax")
        app.navigationBars["Edit Folder"].buttons["Done"].tap()
        confirmAlert("There is already a folder “Tax” here.", in: app)
        XCTAssertEqual(name.value as? String, "Tax", "what was typed is still there")
    }

    @MainActor
    func testATemplateDoesNotTakeAnothersNameAndSaysWhy() {
        let app = openTemplates()
        let template = app.staticTexts["Household Year"].firstMatch
        let row = template.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5))
        row.press(forDuration: 0.05, thenDragTo: row.withOffset(CGVector(dx: -120, dy: 0)))
        app.buttons["Duplicate"].firstMatch.tap()
        let copy = app.staticTexts["Household Year 2"].firstMatch
        XCTAssertTrue(copy.waitForExistence(timeout: Self.timeout), "the copy is listed")
        copy.tap()
        let name = app.textFields["templateName"]
        XCTAssertTrue(name.waitForExistence(timeout: Self.timeout))
        let delete = String(repeating: XCUIKeyboardKey.delete.rawValue, count: 2)
        let why = "Another template is named “Household Year”."
        name.tap()
        name.typeText(delete + "\n")
        confirmAlert(why, in: app)
        XCTAssertEqual(name.value as? String, "Household Year 2", "its own name is back")

        name.tap()
        name.typeText(delete)
        app.navigationBars.buttons["Templates"].firstMatch.tap()
        confirmAlert(why, in: app)
        XCTAssertTrue(copy.exists, "also when the user just goes back")
    }

    /// The sheet closes, and the folder says why: an alert under a sheet would not show.
    @MainActor
    func testAFailureToMakeATemplatesFoldersIsTold() {
        let app = launch(state: UUID().uuidString, readOnly: "Documents/Archive")
        sidebar(of: app).staticTexts["Documents"].tap()
        XCTAssertTrue(row("Archive", in: app).waitForExistence(timeout: Self.timeout))
        row("Archive", in: app).press(forDuration: 1)
        app.buttons["Folder Structure"].firstMatch.tap()
        app.buttons["New Folders from Template"].firstMatch.tap()
        app.buttons["Household Year"].firstMatch.tap()
        let create = app.buttons["Create Folders"].firstMatch
        XCTAssertTrue(create.waitForExistence(timeout: Self.timeout))
        create.tap()
        XCTAssertTrue(app.eventually { !create.exists }, "the sheet closes")
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: Self.timeout), "it says why")
        alert.buttons["OK"].tap()
        XCTAssertTrue(app.eventually { !alert.exists })
    }

    /// A search hides one of the two items selected; the title counts the other.
    @MainActor
    func testTheTitleCountsTheSelectedItemsThatShow() {
        let app = launch(state: UUID().uuidString)
        sidebar(of: app).staticTexts["Documents"].tap()
        XCTAssertTrue(row("Notes.md", in: app).waitForExistence(timeout: Self.timeout))
        app.buttons["Select"].firstMatch.tap()
        row("Notes.md", in: app).tap()
        row("Budget.txt", in: app).tap()
        XCTAssertTrue(
            app.navigationBars["2 Selected"].waitForExistence(timeout: Self.timeout))
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: Self.timeout))
        search.tap()
        search.typeText("Notes")
        XCTAssertTrue(app.eventually { !self.row("Budget.txt", in: app).exists })
        XCTAssertTrue(
            app.eventually { app.navigationBars["1 Selected"].exists },
            app.navigationBars.allElementsBoundByIndex.map(\.identifier).joined(separator: ", "))
    }
}
