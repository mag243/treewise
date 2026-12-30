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

    /// The measurement of a cloud drive, in a test version alone (plan M25): each reading ends
    /// with its times, and a folder made while it listens is found and was told.
    @MainActor
    func testMeasuresACloudDrive() {
        let app = launch(state: UUID().uuidString, cloudDrives: true)
        XCTAssertTrue(
            sidebar(of: app).staticTexts["Documents"].waitForExistence(timeout: Self.timeout))
        openCloudTest(in: app)
        let report = app.staticTexts["cloudTestReport"].firstMatch
        let speed = app.buttons["cloudTestSpeed"].firstMatch
        for time in 2...3 {
            app.buttons["cloudTestScan"].firstMatch.tap()
            XCTAssertTrue(
                app.eventually {
                    report.exists && speed.isEnabled
                        && report.label.components(separatedBy: "whole: 3 folders in ").count
                            == time
                }, "each tap reads the whole drive again")
        }
        speed.tap()
        XCTAssertTrue(app.eventually { report.exists && report.label.contains("24 at a time: 3") })

        let listen = app.buttons["cloudTestListen"].firstMatch
        XCTAssertTrue(app.eventually { listen.isEnabled }, "all readings ended")
        app.buttons["cloudTestExplain"].firstMatch.tap()
        XCTAssertTrue(
            app.eventually { report.label.contains("names alone") && listen.isEnabled },
            report.label)
        XCTAssertTrue(report.label.contains("Projects"), "a slow folder is named")
        listen.tap()
        let compare = app.buttons["cloudTestCompare"].firstMatch
        XCTAssertTrue(compare.waitForExistence(timeout: Self.timeout))
        app.navigationBars["Cloud Drive Test"].buttons.firstMatch.tap()
        app.buttons["Done"].firstMatch.tap()
        XCTAssertTrue(app.eventually { !app.buttons["Done"].exists })
        addFolder("Added", in: app)

        openCloudTest(in: app)
        compare.tap()
        XCTAssertTrue(app.eventually { report.label.contains("Really gone: 0") }, report.label)
        XCTAssertTrue(report.label.contains("Really new: 1"), report.label)
        XCTAssertTrue(report.label.contains("new, depth 1: told"), report.label)
        XCTAssertTrue(report.label.contains("Added"), "what is new is named")
    }

    /// The steps that find what makes copies of a package, in a folder of the user's own.
    @MainActor
    func testReadsATestFolderInSteps() {
        let app = launch(state: UUID().uuidString, cloudDrives: true)
        sidebar(of: app).staticTexts["Documents"].tap()
        XCTAssertTrue(row("Notes.md", in: app).waitForExistence(timeout: Self.timeout))
        openCloudPackageTest(in: app)
        let steps = app.buttons["cloudTestPackages"].firstMatch
        let report = app.staticTexts["cloudTestReport"].firstMatch
        steps.tap()
        XCTAssertTrue(app.eventually { report.exists && report.label.contains("make a folder") })
        app.navigationBars["Cloud Package Test"].buttons.firstMatch.tap()
        app.buttons["Done"].firstMatch.tap()
        XCTAssertTrue(app.eventually { !app.buttons["Done"].exists })
        addFolder("Treewise Test", in: app)
        row("Treewise Test", in: app).tap()
        XCTAssertTrue(app.navigationBars["Treewise Test"].waitForExistence(timeout: Self.timeout))
        addFolder("Demo.app", in: app)

        openCloudPackageTest(in: app)
        steps.tap()
        XCTAssertTrue(app.eventually { report.label.contains("Packages: done") }, report.label)
        XCTAssertEqual(
            report.label.components(separatedBy: ", 0 new").count, 14, "thirteen steps, no copies")
    }

    /// Opens the measurement of a whole drive.
    @MainActor
    private func openCloudTest(in app: XCUIApplication) {
        openTest("cloudTest", showing: app.staticTexts["1. Speed"].firstMatch, in: app)
    }

    /// Opens the steps that read one folder.
    @MainActor
    private func openCloudPackageTest(in app: XCUIApplication) {
        openTest(
            "cloudPackageTest", showing: app.buttons["cloudTestPackages"].firstMatch, in: app)
    }

    /// Opens a page of the test version, below the settings that show at first.
    @MainActor
    private func openTest(_ row: String, showing content: XCUIElement, in app: XCUIApplication) {
        app.buttons["settings"].firstMatch.tap()
        let test = app.buttons[row].firstMatch
        XCTAssertTrue(app.buttons["Done"].firstMatch.waitForExistence(timeout: Self.timeout))
        for _ in 0..<3 where !test.exists || !test.isHittable { app.swipeUp() }
        test.tap()
        XCTAssertTrue(content.waitForExistence(timeout: Self.timeout))
    }

    @MainActor
    private func list(of drive: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)["cloudList-\(drive)"].firstMatch
    }
}
