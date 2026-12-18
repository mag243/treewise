import XCTest

/// The first chapters of the tour video (ADR 0179), in the order of the review notes:
/// starting, browsing, the view and files.
extension ReviewVideoTests {
    /// The last element of `query`: of two with one name, the one in the sheet or the bar
    /// above the folder, as the sidebar comes first.
    @MainActor
    func last(_ query: XCUIElementQuery) -> XCUIElement {
        let count = query.count
        return query.element(boundBy: max(count - 1, 0))
    }

    /// Shows the sample files' top folders, from wherever the walk is.
    @MainActor
    func openSamples(_ walk: Walk) {
        tap(sidebar(of: walk.app).staticTexts["Samples"], in: walk)
        XCTAssertTrue(row("Work", in: walk.app).waitForExistence(timeout: Self.timeout))
    }

    /// The empty start screen, and the sample files added from it.
    @MainActor
    func starting(_ walk: Walk) {
        let app = walk.app
        chapter("1 · Starting", in: walk)
        caption("No files on this device? Tap Try with Sample Files.", in: walk)
        tap(app.buttons["trySampleFiles"].firstMatch, "the start offers them", in: walk)
        XCTAssertTrue(
            row("Photos", in: app).waitForExistence(timeout: Self.makingTimeout),
            "the samples' folders show")
        caption("Treewise adds made-up documents and photos as the location Samples.", in: walk)
        pause()
        caption("Add Location adds your own folders, such as On My iPad or iCloud Drive.", in: walk)
        point(at: app.buttons["Add Location"].firstMatch, in: walk)
    }

    /// Folders, a file in Quick Look, a favorite in the sidebar and the way back.
    @MainActor
    func browsing(_ walk: Walk) {
        let app = walk.app
        chapter("2 · Browsing", in: walk)
        caption("Tap a folder to open it, and a file to look at it.", in: walk)
        tap(row("Documents", in: app), in: walk)
        tap(row("Garden plan.pdf", in: app), in: walk)
        XCTAssertTrue(
            app.otherElements["QLPreviewControllerView"].waitForExistence(timeout: Self.timeout),
            "Quick Look shows the file")
        show(in: walk)
        tap(app.buttons["QLOverlayDoneButtonAccessibilityIdentifier"].firstMatch, in: walk)

        caption("Touch and hold a folder to add it to Favorites.", in: walk)
        touchAndHold(row("Travel", in: app), in: walk)
        tap(app.buttons["Add to Favorites"].firstMatch, in: walk)
        XCTAssertTrue(
            sidebar(of: app).staticTexts["Travel"].waitForExistence(timeout: Self.timeout),
            "the favorite shows in the sidebar")

        caption("The path above the list leads back up.", in: walk)
        tap(last(app.buttons.matching(identifier: "Samples")), "the path's Samples", in: walk)
        XCTAssertTrue(row("Work", in: app).waitForExistence(timeout: Self.timeout))
        tap(row("Documents", in: app), in: walk)
    }

    /// Sorting by a heading, a column hidden and shown again, and file extensions hidden:
    /// the walk goes on without extensions.
    @MainActor
    func viewing(_ walk: Walk) {
        let app = walk.app
        chapter("3 · The view", in: walk)
        caption("Tap a heading to sort by it.", in: walk)
        for heading in ["Size", "Date Modified", "Name"] {
            tap(app.buttons[heading].firstMatch, in: walk)
        }

        caption("Choose which columns show.", in: walk)
        tap(app.buttons["columns"].firstMatch, in: walk)
        tap(app.buttons["Kind"].firstMatch, in: walk)
        XCTAssertTrue(app.eventually { !app.buttons["Kind"].firstMatch.exists }, "hidden")
        show(in: walk)
        caption("And bring a column back.", in: walk)
        tap(app.buttons["columns"].firstMatch, in: walk)
        tap(app.buttons["Kind"].firstMatch, in: walk)
        XCTAssertTrue(app.buttons["Kind"].firstMatch.waitForExistence(timeout: Self.timeout))

        caption("The View menu shows or hides file extensions and hidden files.", in: walk)
        tap(app.buttons["viewMenu"].firstMatch, in: walk)
        tap(app.buttons["Show File Extensions"].firstMatch, in: walk)
        XCTAssertTrue(row("Garden plan", in: app).waitForExistence(timeout: Self.timeout))
    }

    /// Copy and paste, Undo, a new folder and a rename; then `moving` and `trashing`.
    @MainActor
    func files(_ walk: Walk) {
        let app = walk.app
        let undo = app.buttons["undo"].firstMatch
        chapter("4 · Files", in: walk)
        caption("Touch and hold a file for Cut, Copy, Rename and more.", in: walk)
        touchAndHold(row("Budget 2026", in: app), in: walk)
        tap(app.buttons["Copy"].firstMatch, in: walk)
        openSamples(walk)
        tap(row("Work", in: app), in: walk)
        caption("Paste it in another folder.", in: walk)
        tap(app.buttons["Paste"].firstMatch, in: walk)
        XCTAssertTrue(row("Budget 2026", in: app).waitForExistence(timeout: Self.timeout))
        show(row("Budget 2026", in: app), in: walk)

        caption("Undo takes every change back.", in: walk)
        tap(undo, in: walk)
        XCTAssertTrue(app.eventually { !self.row("Budget 2026", in: app).exists }, "undone")
        show(in: walk)

        caption("New Folder makes a folder here.", in: walk)
        tap(app.buttons["New Folder"].firstMatch, in: walk)
        type("Reports", into: app.textFields["name"])
        tap(app.navigationBars["New Folder"].buttons["Create"], in: walk)
        XCTAssertTrue(row("Reports", in: app).waitForExistence(timeout: Self.timeout))
        show(row("Reports", in: app), in: walk)

        caption("Rename a file from its menu.", in: walk)
        touchAndHold(row("Roadmap", in: app), in: walk)
        tap(app.buttons["Rename"].firstMatch, in: walk)
        type("Roadmap 2027", into: app.textFields["name"])
        tap(app.navigationBars["Rename"].buttons["Rename"], in: walk)
        XCTAssertTrue(row("Roadmap 2027", in: app).waitForExistence(timeout: Self.timeout))
        show(row("Roadmap 2027", in: app), in: walk)
        moving(walk)
        trashing(walk)
    }

    /// A drag onto a folder, and Move to, followed into the folder the file went to.
    @MainActor
    private func moving(_ walk: Walk) {
        let app = walk.app
        caption("Drag a file onto a folder to move it there.", in: walk)
        let report = row("Quarterly report", in: app)
        drag(report, onto: row("Reports", in: app), in: walk)
        XCTAssertTrue(app.eventually { !report.exists }, "moved out of Work")
        show(in: walk)

        caption("Move to… shows recent folders, favorites and locations as a tree.", in: walk)
        touchAndHold(row("Roadmap 2027", in: app), in: walk)
        tap(app.buttons["Move to…"].firstMatch, in: walk)
        XCTAssertTrue(app.navigationBars["Move to Folder"].waitForExistence(timeout: Self.timeout))
        caption("An arrow opens a folder in place; a tap chooses the target.", in: walk)
        tap(app.buttons["moveToOpen-Documents"].firstMatch, in: walk)
        tap(last(app.buttons.matching(identifier: "Travel")), "Travel in the tree", in: walk)
        show(in: walk)
        tap(app.buttons["moveToConfirm"].firstMatch, in: walk)
        XCTAssertTrue(app.eventually { !self.row("Roadmap 2027", in: app).exists }, "moved")
        show(in: walk)

        caption("The favorite in the sidebar opens Travel, where the file is now.", in: walk)
        tap(sidebar(of: app).staticTexts["Travel"], in: walk)
        let roadmap = row("Roadmap 2027", in: app)
        XCTAssertTrue(roadmap.waitForExistence(timeout: Self.timeout), "it is in Travel")
        show(roadmap, in: walk)
    }

    /// Two files chosen with Select and moved to the Trash, and Undo that brings them back.
    @MainActor
    private func trashing(_ walk: Walk) {
        let app = walk.app
        openSamples(walk)
        tap(row("Documents", in: app), in: walk)
        caption("Select chooses several files, here for the Trash.", in: walk)
        tap(app.buttons["Select"].firstMatch, in: walk)
        tap(row("Birthdays", in: app), in: walk)
        tap(row("Car insurance", in: app), in: walk)
        tap(app.buttons["Actions"].firstMatch, in: walk)
        tap(app.buttons["Move to Trash"].firstMatch, in: walk)
        XCTAssertTrue(app.eventually { !self.row("Birthdays", in: app).exists }, "in the Trash")
        show(in: walk)
        tap(app.buttons["Done"].firstMatch, in: walk)
        caption("Undo brings both back.", in: walk)
        tap(app.buttons["undo"].firstMatch, in: walk)
        XCTAssertTrue(row("Birthdays", in: app).waitForExistence(timeout: Self.timeout), "back")
        XCTAssertTrue(row("Car insurance", in: app).exists, "both are back")
        show(row("Birthdays", in: app), in: walk)
    }
}
