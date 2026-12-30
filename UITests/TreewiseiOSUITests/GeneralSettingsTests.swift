import XCTest

/// Settings' General tab on the iPad (ADR 0143, ADR 0144): syncing through the cloud drives,
/// on unless turned off, and kept off.
final class GeneralSettingsTests: XCTestCase {
    private static let timeout: TimeInterval = 10

    override func setUp() async throws {
        continueAfterFailure = false
        await MainActor.run { XCUIDevice.shared.orientation = .landscapeLeft }
    }

    @MainActor
    func testSyncingIsOnAndStaysOffOnceTurnedOff() {
        let state = UUID().uuidString
        let app = launch(state: state)
        XCTAssertTrue(
            sidebar(of: app).staticTexts["Documents"].waitForExistence(timeout: Self.timeout))
        app.buttons["settings"].firstMatch.tap()
        let syncs = app.switches["syncsSettings"].firstMatch
        XCTAssertTrue(syncs.waitForExistence(timeout: Self.timeout), "General opens first")
        XCTAssertEqual(syncs.value as? String, "1", "on by default")

        syncs.switches.firstMatch.tap()
        XCTAssertTrue(app.eventually { syncs.value as? String == "0" })
        app.terminate()

        let again = launch(state: state)
        again.buttons["settings"].firstMatch.tap()
        let kept = again.switches["syncsSettings"].firstMatch
        XCTAssertTrue(kept.waitForExistence(timeout: Self.timeout))
        XCTAssertEqual(kept.value as? String, "0", "kept off")
    }

    /// The list of a cloud drive's folders starts at the first search (ADR 0218); the folder
    /// shown is in it before.
    @MainActor
    func testSaysHowFarTheListOfACloudDriveIs() {
        let app = launch(state: UUID().uuidString, cloudDrives: true)
        XCTAssertTrue(
            sidebar(of: app).staticTexts["Documents"].waitForExistence(timeout: Self.timeout))
        app.buttons["settings"].firstMatch.tap()
        for name in ["Documents", "Work"] {
            let list = list(of: name, in: app)
            XCTAssertTrue(list.waitForExistence(timeout: Self.timeout), name)
            XCTAssertTrue(app.eventually { list.label.contains("Starts when you search") }, name)
        }
        app.buttons["Done"].firstMatch.tap()

        let field = app.textFields["goToFolderField"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: Self.timeout))
        field.tap()
        field.typeText("photos")
        XCTAssertTrue(
            app.buttons["goToFolder-Photos"].firstMatch.waitForExistence(timeout: Self.timeout))
        app.buttons["Cancel"].firstMatch.tap()
        app.buttons["settings"].firstMatch.tap()
        let work = list(of: "Work", in: app)
        XCTAssertTrue(work.waitForExistence(timeout: Self.timeout))
        XCTAssertTrue(
            app.eventually { work.label.contains("folder") && work.label.contains(" at ") },
            "the count and when the reading ended")
    }

    @MainActor
    private func list(of drive: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)["cloudList-\(drive)"].firstMatch
    }
}
