import XCTest

/// All windows share one Undo, so a change outlives the window it was made in.
extension LaunchTests {
    @MainActor
    func testUndoTakesARenameBackAfterItsWindowClosed() throws {
        let root = try XCTUnwrap(self.root)
        func exists(_ name: String) -> Bool {
            FileManager.default.fileExists(atPath: root.appendingPathComponent(name).path)
        }
        let app = try launchApp()
        XCTAssertTrue(
            app.windows.firstMatch.tables.staticTexts["Notes.md"].appeared(
                timeout: Self.launchTimeout))
        openWindowBeside(in: app)
        let window = app.windows.firstMatch
        let notes = window.tables.staticTexts["Notes.md"]
        XCTAssertTrue(notes.appeared(timeout: Self.launchTimeout))
        notes.click()
        app.typeKey(.return, modifierFlags: [])
        let field = window.tables.textFields.firstMatch
        XCTAssertTrue(field.appeared(timeout: Self.launchTimeout), "renaming starts")
        field.typeText("Renamed\r")
        XCTAssertTrue(app.eventually { exists("Renamed.md") }, "the file has its new name")
        waitUntilUndoable("Undo Rename", in: app)

        app.typeKey("w", modifierFlags: .command)
        XCTAssertTrue(app.eventually { app.windows.count == 1 }, "its window closes")
        waitUntilUndoable("Undo Rename", in: app)
        app.typeKey("z", modifierFlags: .command)
        XCTAssertTrue(app.eventually { exists("Notes.md") }, "Undo brings the old name back")
        XCTAssertEqual(app.state, .runningForeground, "Treewise keeps running")
    }

    /// Undo beside Go to takes back that copy alone, so it goes when another window does
    /// something (ADR 0215).
    @MainActor
    func testUndoInTheStatusBarGoesWhenAnotherWindowDoesSomething() throws {
        let app = try launchApp()
        let front = app.windows.firstMatch
        XCTAssertTrue(
            front.tables.staticTexts["Notes.md"].appeared(timeout: Self.launchTimeout))
        openWindowBeside(in: app)
        let notes = front.tables.staticTexts["Notes.md"]
        XCTAssertTrue(notes.appeared(timeout: Self.launchTimeout))
        notes.rightClick()
        front.tables.menus.submenuItem("Documents", in: "Copy to").firstMatch.click()
        let undo = app.links["Undo"]
        let goTo = app.links["Go to “Documents”"]
        XCTAssertTrue(undo.appeared(timeout: Self.launchTimeout), "the copy can be undone")
        XCTAssertTrue(goTo.exists)

        app.typeKey("`", modifierFlags: .command)
        makeNewFolder(in: app)
        XCTAssertTrue(undo.disappeared(timeout: Self.launchTimeout), "its Undo goes")
        XCTAssertTrue(goTo.exists, "the way there stays")
    }

    /// So does Undo Rename in what Suggest Names did.
    @MainActor
    func testUndoRenameGoesWhenAnotherWindowDoesSomething() throws {
        _ = try makeHolidayFolder()
        let app = try launchApp()
        let review = try openReview(of: Self.oddName, in: app)
        usePattern("Trip {seq}", in: review)
        review.buttons["Approve All"].click()
        let rename = review.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Rename 1'"))
            .firstMatch
        XCTAssertTrue(rename.appeared(timeout: Self.launchTimeout), "one is approved")
        rename.click()
        let undo = app.buttons["Undo Rename"]
        XCTAssertTrue(undo.appeared(timeout: Self.launchTimeout), "the result shows")

        app.typeKey("`", modifierFlags: .command)
        makeNewFolder(in: app)
        XCTAssertTrue(undo.disappeared(timeout: Self.launchTimeout), "Undo Rename goes")
        XCTAssertTrue(app.buttons["Done"].exists, "the result stays")
    }

    /// Makes a folder in the front window, which keeps the name it gets.
    @MainActor
    private func makeNewFolder(in app: XCUIApplication) {
        app.typeKey("n", modifierFlags: [.command, .shift])
        let field = app.windows.firstMatch.tables.textFields.firstMatch
        XCTAssertTrue(field.appeared(timeout: Self.launchTimeout), "a new folder is named")
        app.typeKey(.return, modifierFlags: [])
    }
}
