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
}
