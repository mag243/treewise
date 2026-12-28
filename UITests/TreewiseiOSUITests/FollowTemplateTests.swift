import XCTest

/// Follow Template ▸ on the iPad (ADR 0199, ADR 0211): a folder stops following its template,
/// follows it again with Undo or from the menu, and takes the folder beside it along.
final class FollowTemplateTests: XCTestCase {
    private static let timeout: TimeInterval = 10

    override func setUp() async throws {
        continueAfterFailure = false
        await MainActor.run { XCUIDevice.shared.orientation = .landscapeLeft }
    }

    /// The app with a year's folder made from Household Year in Archive, and that folder's
    /// name.
    @MainActor
    private func openYear() -> (app: XCUIApplication, year: String) {
        let app = launch(state: UUID().uuidString)
        sidebar(of: app).staticTexts["Documents"].tap()
        let year = makeHouseholdYear(in: "Archive", of: app).label
        XCTAssertTrue(app.eventually { self.follows(year, in: app) }, "it follows its template")
        return (app, year)
    }

    @MainActor
    private func follows(_ name: String, in app: XCUIApplication) -> Bool {
        row(name, in: app).value as? String == "Follows template “Household Year”"
    }

    @MainActor
    func testAFolderStopsFollowingAndUndoLetsItFollowAgain() {
        let (app, year) = openYear()
        stopFollowing(year, in: app)
        XCTAssertTrue(app.eventually { !self.follows(year, in: app) }, "it stopped")
        let undo = app.buttons["undo"].firstMatch
        XCTAssertTrue(app.eventually { undo.isEnabled })
        undo.tap()
        XCTAssertTrue(app.eventually { self.follows(year, in: app) }, "it follows again")
    }

    @MainActor
    func testAFolderFollowsATemplateWithTheOneBesideIt() throws {
        let (app, year) = openYear()
        stopFollowing(year, in: app)
        let next = try makeNextYear(after: year, in: app)
        XCTAssertFalse(follows(next, in: app), "last year's folder followed none")

        openFollowTemplate(of: year, in: app)
        XCTAssertTrue(app.staticTexts["Fits This Folder"].firstMatch.exists, "it fits")
        app.buttons["Household Year…"].firstMatch.tap()
        let beside = app.buttons[next].firstMatch
        XCTAssertTrue(beside.waitForExistence(timeout: Self.timeout), "the other year fits too")
        beside.tap()
        let follow = app.buttons["followTemplate"].firstMatch
        XCTAssertTrue(app.eventually { follow.label == "Follow for 2 Folders" })
        follow.tap()
        XCTAssertTrue(
            app.eventually { self.follows(year, in: app) && self.follows(next, in: app) },
            "both follow it")
    }
}
