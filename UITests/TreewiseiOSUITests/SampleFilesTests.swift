import XCTest

/// The sample files to try Treewise with (ADR 0178): offered on the start screen and in
/// Settings while their location is not in the list or their folder is gone, added as a
/// location like any other, with files that open and names to try the proposals on.
final class SampleFilesTests: XCTestCase {
    private static let timeout: TimeInterval = 10
    /// Making the files draws their photos, which takes longer than a tap's answer.
    private static let makingTimeout: TimeInterval = 30

    override func setUp() async throws {
        continueAfterFailure = false
        await MainActor.run { XCUIDevice.shared.orientation = .landscapeLeft }
    }

    /// Starts without locations in the state `state` and adds the sample files from the
    /// start screen.
    @MainActor
    private func launchWithSamples(state: String = UUID().uuidString) -> XCUIApplication {
        let app = launch(state: state, fixture: false)
        let offer = app.buttons["trySampleFiles"].firstMatch
        XCTAssertTrue(offer.waitForExistence(timeout: Self.timeout), "the start offers them")
        offer.tap()
        XCTAssertTrue(
            row("Photos", in: app).waitForExistence(timeout: Self.makingTimeout),
            "the samples' folders show")
        return app
    }

    @MainActor
    func testTheStartAddsTheSampleFilesAsALocation() {
        let app = launchWithSamples()
        XCTAssertTrue(sidebar(of: app).staticTexts["Samples"].exists, "a location in the sidebar")
        XCTAssertTrue(row("Documents", in: app).exists)
        XCTAssertTrue(row("Work", in: app).exists)
        XCTAssertFalse(app.buttons["trySampleFiles"].exists, "no longer offered")
    }

    @MainActor
    func testSettingsAddsTheSampleFilesAndItsRowGoes() {
        let app = launch(state: UUID().uuidString)
        XCTAssertTrue(
            sidebar(of: app).staticTexts["Documents"].waitForExistence(timeout: Self.timeout))
        app.buttons["settings"].firstMatch.tap()
        let add = app.buttons["addSampleFiles"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: Self.timeout), "General offers them")

        add.tap()

        XCTAssertTrue(add.waitForNonExistence(timeout: Self.makingTimeout), "the row goes")
        app.buttons["Done"].firstMatch.tap()
        XCTAssertTrue(
            sidebar(of: app).staticTexts["Samples"].waitForExistence(timeout: Self.timeout),
            "beside the locations there were")
        XCTAssertTrue(sidebar(of: app).staticTexts["Work"].exists)
    }

    /// Removing the location forgets it and deletes nothing: added again, the folder is as
    /// it was left, with the folder made in it.
    @MainActor
    func testRemovingTheLocationOffersThemAgainAndKeepsTheFiles() {
        let app = launchWithSamples()
        app.buttons["New Folder"].firstMatch.tap()
        let sheet = app.navigationBars["New Folder"]
        XCTAssertTrue(sheet.waitForExistence(timeout: Self.timeout))
        app.textFields["name"].typeText("Mine")
        sheet.buttons["Create"].tap()
        XCTAssertTrue(row("Mine", in: app).waitForExistence(timeout: Self.timeout))

        sidebar(of: app).staticTexts["Samples"].press(forDuration: 1)
        app.buttons["Remove Location"].firstMatch.tap()

        let offer = app.buttons["trySampleFiles"].firstMatch
        XCTAssertTrue(offer.waitForExistence(timeout: Self.timeout), "offered again")
        XCTAssertFalse(sidebar(of: app).staticTexts["Samples"].exists)
        offer.tap()
        XCTAssertTrue(
            row("Mine", in: app).waitForExistence(timeout: Self.makingTimeout),
            "the folder as it was left")
        XCTAssertTrue(row("Photos", in: app).exists)
    }

    /// The folder deleted outside Treewise, as in the Files app: the files are offered
    /// again, made anew, and their location stays one.
    @MainActor
    func testTheSampleFilesAreMadeAnewAsTheSameLocationOnceTheirFolderIsGone() {
        let state = UUID().uuidString
        let app = launchWithSamples(state: state)
        app.terminate()

        let again = launch(state: state, fixture: false, removing: "Samples")
        let offer = again.buttons["trySampleFiles"].firstMatch
        XCTAssertTrue(offer.waitForExistence(timeout: Self.timeout), "offered again")
        offer.tap()

        XCTAssertTrue(
            row("Photos", in: again).waitForExistence(timeout: Self.makingTimeout), "made anew")
        let named = sidebar(of: again).descendants(matching: .any).matching(
            NSPredicate(
                format: "label == 'Samples' AND elementType == %d",
                XCUIElement.ElementType.button.rawValue))
        XCTAssertEqual(named.count, 0, "no location out of reach beside it")
        XCTAssertTrue(sidebar(of: again).staticTexts["Samples"].exists)
    }

    @MainActor
    func testASampleDocumentOpensInQuickLook() {
        let app = launchWithSamples()
        row("Documents", in: app).tap()
        let plan = row("Garden plan.pdf", in: app)
        XCTAssertTrue(plan.waitForExistence(timeout: Self.timeout))
        plan.tap()
        XCTAssertTrue(
            app.otherElements["QLPreviewControllerView"].waitForExistence(timeout: Self.timeout),
            "Quick Look shows the file")
    }

    /// Rename with Suggestions names the camera's photo after the summer's others, by the
    /// day it was taken.
    @MainActor
    func testTheCamerasPhotoIsProposedTheNameOfTheSummersOthers() {
        let app = launchWithSamples()
        row("Photos", in: app).tap()
        let summer = row("Summer 2026", in: app)
        XCTAssertTrue(summer.waitForExistence(timeout: Self.timeout))
        summer.tap()
        let photo = row("IMG_4127.jpg", in: app)
        XCTAssertTrue(photo.waitForExistence(timeout: Self.timeout))

        photo.press(forDuration: 1)
        app.buttons["Rename with Suggestions…"].firstMatch.tap()

        let suggestion = app.buttons["suggestion-0"]
        XCTAssertTrue(suggestion.waitForExistence(timeout: Self.timeout), "a proposal")
        XCTAssertTrue(
            suggestion.label.hasPrefix("2026-07-15 Cornwall"), "proposed: \(suggestion.label)")
    }

    /// Suggest Names gives the invoices named by their sender alone the date written in them.
    @MainActor
    func testSuggestNamesDatesTheInvoicesNamedBySenderAlone() {
        let app = launchWithSamples()
        row("Documents", in: app).tap()
        let invoices = row("Invoices", in: app)
        XCTAssertTrue(invoices.waitForExistence(timeout: Self.timeout))
        invoices.tap()
        XCTAssertTrue(row("Harbour Garage.pdf", in: app).waitForExistence(timeout: Self.timeout))

        app.buttons["viewMenu"].firstMatch.tap()
        app.buttons["Suggest Names for Whole Folder…"].firstMatch.tap()

        let proposal = app.textFields["proposal-Harbour Garage.pdf"].firstMatch
        XCTAssertTrue(proposal.waitForExistence(timeout: Self.timeout), "the overview opens")
        XCTAssertTrue(
            app.eventually {
                (proposal.value as? String)?.hasPrefix("2026-06-02 Harbour Garage") == true
            }, "proposed: \(proposal.value as? String ?? "nothing")")
    }
}
