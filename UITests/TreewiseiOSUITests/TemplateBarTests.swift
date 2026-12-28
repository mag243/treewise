import XCTest

/// The bar that offers folders to make, on the iPad (ADR 0211): last year's folders in a new
/// year's, the folders a year lacks, and closing it.
final class TemplateBarTests: XCTestCase {
    private static let timeout: TimeInterval = 10

    override func setUp() async throws {
        continueAfterFailure = false
        await MainActor.run { XCUIDevice.shared.orientation = .landscapeLeft }
    }

    /// Makes the folders of Household Year in Archive and an empty folder for the year after,
    /// opens that one, and gives the names of both.
    @MainActor
    private func openNextYear(in app: XCUIApplication) throws -> (before: String, year: String) {
        sidebar(of: app).staticTexts["Documents"].tap()
        let before = makeHouseholdYear(in: "Archive", of: app).label
        let year = try String(XCTUnwrap(Int(before)) + 1)
        addFolder(year, in: app)
        row(year, in: app).tap()
        return (before, year)
    }

    @MainActor
    func testANewYearGetsTheFoldersOfTheYearBefore() throws {
        let app = launch(state: UUID().uuidString)
        let (before, year) = try openNextYear(in: app)
        let bar = app.staticTexts["\(year) is empty. Create the folders of \(before) here?"]
        XCTAssertTrue(bar.waitForExistence(timeout: Self.timeout), "the bar offers them")
        app.buttons["Create Folders…"].firstMatch.tap()
        let create = app.buttons["Create Folders"].firstMatch
        XCTAssertTrue(create.waitForExistence(timeout: Self.timeout), "the sheet opens")
        create.tap()
        XCTAssertTrue(row("Receipts", in: app).waitForExistence(timeout: Self.timeout))
        XCTAssertTrue(app.eventually { !bar.exists }, "nothing is left to offer")
        app.buttons["Enclosing Folder"].firstMatch.tap()
        XCTAssertTrue(
            app.eventually {
                self.row(year, in: app).value as? String == "Follows template “Household Year”"
            }, "it follows the template last year's folder follows")
    }

    @MainActor
    func testAYearSaysWhatItLacksAndTheBarStaysClosed() throws {
        let app = launch(state: UUID().uuidString)
        let (before, year) = try openNextYear(in: app)
        addFolder("Tax", in: app)
        let bar = app.staticTexts["\(year) lacks 2 folders of \(before)."]
        XCTAssertTrue(bar.waitForExistence(timeout: Self.timeout), "Appeals in Tax, and Receipts")
        app.buttons["templateBarClose"].firstMatch.tap()
        let these = app.buttons["Don’t Show These Folders"].firstMatch
        XCTAssertTrue(these.waitForExistence(timeout: Self.timeout))
        these.tap()
        XCTAssertTrue(app.eventually { !bar.exists })
        app.buttons["Enclosing Folder"].firstMatch.tap()
        XCTAssertTrue(row(before, in: app).waitForExistence(timeout: Self.timeout))
        row(year, in: app).tap()
        XCTAssertTrue(row("Tax", in: app).waitForExistence(timeout: Self.timeout))
        XCTAssertFalse(bar.waitForExistence(timeout: 2), "closed for good")
    }
}
