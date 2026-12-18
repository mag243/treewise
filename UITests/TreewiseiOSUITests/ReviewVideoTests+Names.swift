import XCTest

/// The last chapters of the tour video (ADR 0179): names proposed from a folder's own
/// pattern, folder templates and Settings.
extension ReviewVideoTests {
    /// A name in the folder that starts with `prefix`.
    @MainActor
    private func row(startingWith prefix: String, in app: XCUIApplication) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", prefix)).firstMatch
    }

    /// The name Suggest Names gives the first scan in one sender's folder: the date written
    /// in it and the folder's name.
    private static let scansName = "2026-04-08 Greenfield Energy"

    /// Rename with Suggestions on the camera's photo, and Suggest Names for Whole Folder on
    /// one sender's invoices, two of them scans.
    @MainActor
    func names(_ walk: Walk) {
        let app = walk.app
        chapter("5 · Names", in: walk)
        openSamples(walk)
        tap(row("Photos", in: app), in: walk)
        tap(row("Summer 2026", in: app), in: walk)
        caption("The camera named one photo; the others have a date and a place.", in: walk)
        touchAndHold(row("IMG_4127", in: app), in: walk)
        tap(app.buttons["Rename with Suggestions…"].firstMatch, in: walk)
        caption("Treewise proposes the others' pattern, with the day it was taken.", in: walk)
        tap(app.buttons["suggestion-0"], "a proposal", in: walk)
        tap(app.navigationBars["Rename"].buttons["Rename"], in: walk)
        XCTAssertTrue(
            row(startingWith: "2026-07-15 Cornwall", in: app).waitForExistence(
                timeout: Self.timeout), "renamed as proposed")

        openSamples(walk)
        tap(row("Documents", in: app), in: walk)
        tap(row("Invoices", in: app), in: walk)
        tap(row("Greenfield Energy", in: app), in: walk)
        caption("This folder's invoices are named by date and the folder; two are scans.", in: walk)
        tap(app.buttons["viewMenu"].firstMatch, in: walk)
        tap(app.buttons["Suggest Names for Whole Folder…"].firstMatch, in: walk)
        let proposal = app.textFields.matching(
            NSPredicate(format: "identifier BEGINSWITH 'proposal-Scan 0412'")
        ).firstMatch
        XCTAssertTrue(proposal.waitForExistence(timeout: Self.timeout), "the overview opens")
        XCTAssertTrue(
            app.eventually {
                (proposal.value as? String)?.hasPrefix(Self.scansName) == true
            }, "proposed: \(proposal.value as? String ?? "nothing")")
        caption("Treewise proposes the date written in each and the folder's name.", in: walk)
        show(in: walk)
        tap(app.buttons["Approve All"].firstMatch, in: walk)
        // The button counts what it renames: Rename 2 Items.
        let rename = app.navigationBars.buttons.matching(
            NSPredicate(format: "label BEGINSWITH 'Rename '")
        ).firstMatch
        tap(rename, "the overview's Rename", in: walk)
        XCTAssertTrue(
            row(startingWith: Self.scansName, in: app).waitForExistence(
                timeout: Self.timeout), "renamed as proposed")
        show(in: walk)
    }

    /// A folder's structure saved as a template and made in another folder, and Settings.
    @MainActor
    func templatesAndSettings(_ walk: Walk) {
        let app = walk.app
        chapter("6 · Folder templates and Settings", in: walk)
        openSamples(walk)
        caption("Save a folder's structure as a template.", in: walk)
        touchAndHold(row("Documents", in: app), in: walk)
        tap(app.buttons["Folder Structure"].firstMatch, in: walk)
        tap(app.buttons["Save as Template…"].firstMatch, in: walk)
        XCTAssertTrue(app.textFields["templateName"].waitForExistence(timeout: Self.timeout))
        tap(app.buttons["Save"].firstMatch, in: walk)

        caption("New Folders from Template makes the same folders elsewhere.", in: walk)
        touchAndHold(row("Photos", in: app), in: walk)
        tap(app.buttons["Folder Structure"].firstMatch, in: walk)
        tap(app.buttons["New Folders from Template"].firstMatch, in: walk)
        tap(last(app.buttons.matching(identifier: "Documents")), "the template", in: walk)
        tap(app.buttons["Create Folders"].firstMatch, in: walk)
        tap(row("Photos", in: app), in: walk)
        // The new Documents beside the photos, then the folders made in it.
        tap(row("Documents", in: app), in: walk)
        XCTAssertTrue(
            row("Invoices", in: app).waitForExistence(timeout: Self.timeout),
            "the template's folders are made")
        show(in: walk)

        renamingInAllYears(walk)
        caption("Settings holds the templates and the name patterns.", in: walk)
        tap(app.buttons["settings"].firstMatch, in: walk)
        tap(app.buttons["Templates"].firstMatch, in: walk)
        show(in: walk)
        caption("Under General, Add Sample Files adds the samples again once removed.", in: walk)
        tap(app.buttons["General"].firstMatch, in: walk)
        show(in: walk)
        tap(app.buttons["Done"].firstMatch, in: walk)
    }

    /// A folder of the last year in Finances renamed in the year before it too (ADR 0139).
    @MainActor
    private func renamingInAllYears(_ walk: Walk) {
        let app = walk.app
        openSamples(walk)
        tap(row("Finances", in: app), in: walk)
        caption("Finances holds a folder for each year, with the same folders.", in: walk)
        tap(row("2025", in: app), in: walk)
        touchAndHold(row("Tax", in: app), in: walk)
        tap(app.buttons["Rename in All Years…"].firstMatch, in: walk)
        let name = app.textFields["renameInAllYearsName"]
        XCTAssertTrue(name.waitForExistence(timeout: Self.timeout), "the sheet opens")
        caption("Rename in All Years gives the folder its new name in every year.", in: walk)
        tap(name, in: walk)
        type("es", into: name)
        show(in: walk)
        tap(app.buttons["renameInAllYearsRename"].firstMatch, in: walk)
        XCTAssertTrue(row("Taxes", in: app).waitForExistence(timeout: Self.timeout), "2025")
        show(row("Taxes", in: app), in: walk)
        tap(app.buttons["Back"].firstMatch, in: walk)
        tap(row("2024", in: app), in: walk)
        XCTAssertTrue(row("Taxes", in: app).waitForExistence(timeout: Self.timeout), "2024")
        show(row("Taxes", in: app), in: walk)
    }
}
