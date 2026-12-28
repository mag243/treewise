import XCTest

/// The marks on folders on the iPad (ADR 0210): a folder made from a template says that it
/// follows it, until Settings turns that mark off.
final class FolderMarksTests: XCTestCase {
    private static let timeout: TimeInterval = 10
    private static let meaning = "Follows template “Household Year”"

    override func setUp() async throws {
        continueAfterFailure = false
        await MainActor.run { XCUIDevice.shared.orientation = .landscapeLeft }
    }

    @MainActor
    func testAFolderThatFollowsATemplateIsMarkedUnlessTurnedOff() {
        let app = launch(state: UUID().uuidString)
        sidebar(of: app).staticTexts["Documents"].tap()
        let year = makeHouseholdYear(in: "Archive", of: app)
        XCTAssertTrue(app.eventually { year.value as? String == Self.meaning }, "it is marked")

        app.buttons["settings"].firstMatch.tap()
        let marks = app.switches["marksTemplates"].firstMatch
        XCTAssertTrue(marks.waitForExistence(timeout: Self.timeout))
        XCTAssertEqual(marks.value as? String, "1", "on by default")
        marks.switches.firstMatch.tap()
        XCTAssertTrue(app.eventually { marks.value as? String == "0" })
        app.buttons["Done"].firstMatch.tap()
        XCTAssertTrue(app.eventually { year.value as? String != Self.meaning }, "turned off")
    }
}
