import XCTest

/// Go to Folder on the iPad (ADR 0213): the sidebar's field, with the keys, and the row at
/// the bottom while the sidebar is hidden.
final class GoToFolderTests: XCTestCase {
    private static let timeout: TimeInterval = 10

    override func setUp() async throws {
        continueAfterFailure = false
        // The sidebar stays beside the folder in landscape.
        await MainActor.run { XCUIDevice.shared.orientation = .landscapeLeft }
    }

    @MainActor
    private func openDocuments() -> XCUIApplication {
        let app = launch(state: UUID().uuidString)
        sidebar(of: app).staticTexts["Documents"].tap()
        XCTAssertTrue(row("Notes.md", in: app).waitForExistence(timeout: Self.timeout))
        return app
    }

    @MainActor
    func testTheKeysGoToTheFieldChooseAndOpen() {
        let app = openDocuments()
        XCTAssertFalse(app.buttons["Go to Folder…"].exists, "the keys show no button")
        // iPadOS builds the menus at the first key with ⌘, which the simulator then loses.
        app.typeKey("g", modifierFlags: [.command, .shift])
        if !app.buttons["Cancel"].waitForExistence(timeout: 2) {
            app.typeKey("g", modifierFlags: [.command, .shift])
        }
        XCTAssertTrue(app.buttons["Cancel"].waitForExistence(timeout: Self.timeout))
        app.typeText("ts")
        let documents = app.buttons["goToFolder-Documents"].firstMatch
        let projects = app.buttons["goToFolder-Projects"].firstMatch
        XCTAssertTrue(documents.waitForExistence(timeout: Self.timeout))
        XCTAssertTrue(projects.waitForExistence(timeout: Self.timeout))
        XCTAssertTrue(app.eventually { projects.isSelected }, "the one in this folder is first")
        XCTAssertFalse(documents.isSelected, "the folder shown is not marked as well")
        app.typeKey(.downArrow, modifierFlags: [])
        XCTAssertTrue(app.eventually { documents.isSelected && !projects.isSelected })
        app.typeKey(.upArrow, modifierFlags: [])
        XCTAssertTrue(app.eventually { projects.isSelected && !documents.isSelected })
        app.typeText("\n")
        XCTAssertTrue(app.navigationBars["Projects"].waitForExistence(timeout: Self.timeout))
        XCTAssertTrue(
            sidebar(of: app).staticTexts["Work"].waitForExistence(timeout: Self.timeout),
            "the sidebar shows the locations again")
    }

    @MainActor
    func testAFolderTappedInTheSidebarOpensAndIsRecentNextTime() {
        let app = openDocuments()
        let field = app.textFields["goToFolderField"].firstMatch
        field.tap()
        field.typeText("photos")
        app.buttons["goToFolder-Photos"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Photos"].waitForExistence(timeout: Self.timeout))
        sidebar(of: app).staticTexts["Work"].firstMatch.tap()
        XCTAssertTrue(row("Report.txt", in: app).waitForExistence(timeout: Self.timeout))
        field.tap()
        XCTAssertTrue(app.staticTexts["Recent"].waitForExistence(timeout: Self.timeout))
        XCTAssertTrue(app.buttons["goToFolder-Photos"].firstMatch.exists)
        app.buttons["Cancel"].firstMatch.tap()
        XCTAssertTrue(
            sidebar(of: app).staticTexts["Documents"].waitForExistence(timeout: Self.timeout))
    }

    /// A folder in a cloud drive that was never opened is found through the list (ADR 0218).
    @MainActor
    func testFindsAFolderInACloudDrive() {
        let app = launch(state: UUID().uuidString, cloudDrives: true)
        let field = app.textFields["goToFolderField"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: Self.timeout))
        field.tap()
        field.typeText("photos")
        let photos = app.buttons["goToFolder-Photos"].firstMatch
        XCTAssertTrue(photos.waitForExistence(timeout: Self.timeout))
        photos.tap()
        XCTAssertTrue(app.navigationBars["Photos"].waitForExistence(timeout: Self.timeout))
    }

    @MainActor
    func testWithoutTheSidebarTheRowOpensTheSheetAndHomeShowsTheSidebar() {
        // Started upright, the iPad leaves the sidebar out.
        XCUIDevice.shared.orientation = .portrait
        let app = launch(state: UUID().uuidString)
        let button = app.toolbars.buttons["goToFolder"].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: Self.timeout), "the row at the bottom")
        button.tap()
        let sheet = app.navigationBars["Go to Folder"]
        XCTAssertTrue(sheet.waitForExistence(timeout: Self.timeout))
        sheet.buttons["Cancel"].tap()
        XCTAssertTrue(app.eventually { !sheet.exists })
        app.toolbars.buttons["home"].firstMatch.tap()
        XCTAssertTrue(
            sidebar(of: app).staticTexts["Work"].waitForExistence(timeout: Self.timeout))
        XCTAssertTrue(app.eventually { !button.exists }, "the sidebar has the field")
    }

    @MainActor
    func testSettingsForgetsTheRecentFolders() {
        let app = openDocuments()
        app.buttons["settings"].firstMatch.tap()
        let clear = app.buttons["clearRecentFolders"].firstMatch
        XCTAssertTrue(clear.waitForExistence(timeout: Self.timeout))
        XCTAssertTrue(clear.isEnabled)
        clear.tap()
        XCTAssertTrue(app.eventually { !clear.isEnabled }, "none left")
    }
}
