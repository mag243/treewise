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
    private func launchWithSamples(
        state: String = UUID().uuidString, inDocuments: Bool = false
    ) -> XCUIApplication {
        let app = launch(state: state, fixture: false, samplesInDocuments: inDocuments)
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
        // A location out of reach is a button to connect it again; one in reach is not.
        XCTAssertFalse(
            sidebar(of: again).buttons["Samples"].exists, "no location out of reach beside it")
        XCTAssertTrue(sidebar(of: again).staticTexts["Samples"].exists)
    }

    /// The sample files where a user's are, in the app's own Documents folder: added as a
    /// location, there again after a relaunch, and with a Trash, so Move to Trash asks
    /// nothing.
    @MainActor
    func testTheSampleFilesInTheAppsDocumentsStayAndHaveATrash() {
        let state = UUID().uuidString
        let app = launchWithSamples(state: state, inDocuments: true)
        XCUIDevice.shared.press(.home)
        app.terminate()

        let again = launch(state: state, fixture: false, samplesInDocuments: true)
        XCTAssertTrue(
            sidebar(of: again).staticTexts["Samples"].waitForExistence(timeout: Self.timeout),
            "the location is kept")
        sidebar(of: again).staticTexts["Samples"].tap()
        let documents = row("Documents", in: again)
        XCTAssertTrue(documents.waitForExistence(timeout: Self.timeout))
        documents.tap()
        let birthdays = row("Birthdays.txt", in: again)
        XCTAssertTrue(birthdays.waitForExistence(timeout: Self.timeout))

        birthdays.press(forDuration: 1)
        again.buttons["Move to Trash"].firstMatch.tap()

        XCTAssertTrue(again.eventually { !birthdays.exists }, "moved to the Trash")
        XCTAssertFalse(again.alerts.firstMatch.exists, "without a question")
        XCTAssertTrue(row("Budget 2026.csv", in: again).exists, "the rest stays")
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

    /// Suggest Names gives the invoices named by their sender alone the day the file was made.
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
