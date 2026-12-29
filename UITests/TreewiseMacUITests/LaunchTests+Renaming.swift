import XCTest

/// Renaming with a click on the selected name (ADR 0039).
extension LaunchTests {
    /// How far into the name's field the click lands: on the first letters.
    private static let nameStart: CGFloat = 0.1
    /// Long enough for the list to have shown a file that another app added.
    private static let arrival: TimeInterval = 3

    @MainActor
    func testClickingTheSelectedNameRenamesIt() throws {
        let app = try launchApp()
        let documents = app.tables.staticTexts["Documents"]
        XCTAssertTrue(documents.appeared(timeout: Self.launchTimeout))
        // Selected with the keyboard, so the click on the name is a single click.
        app.tables.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.9)).click()
        app.typeKey(.downArrow, modifierFlags: [])
        // On the word itself: the name's field runs on to the end of the column,
        // and a click on its empty part does not rename.
        documents.coordinate(withNormalizedOffset: CGVector(dx: Self.nameStart, dy: 0.5)).click()
        // Once the double-click interval passes the name is in a text field.
        let field = app.tables.textFields.firstMatch
        XCTAssertTrue(
            field.appeared(timeout: Self.launchTimeout),
            "a click on the selected name starts renaming it")
        app.typeText("Papers\r")
        let root = try XCTUnwrap(root)
        let renamed = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in
                FileManager.default.fileExists(atPath: root.appendingPathComponent("Papers").path)
            }, object: nil)
        XCTAssertEqual(
            XCTWaiter.wait(for: [renamed], timeout: Self.launchTimeout), .completed,
            "Return renames the folder")
    }

    /// Rename on another item while a name is being typed keeps that name for its own item.
    @MainActor
    func testRenamingAnotherItemKeepsEachItsOwnName() throws {
        let root = try XCTUnwrap(self.root)
        func exists(_ name: String) -> Bool {
            FileManager.default.fileExists(atPath: root.appendingPathComponent(name).path)
        }
        let app = try launchApp()
        let notes = app.tables.staticTexts["Notes.md"]
        XCTAssertTrue(notes.appeared(timeout: Self.launchTimeout))
        notes.click()
        app.typeKey(.return, modifierFlags: [])
        XCTAssertTrue(
            app.tables.textFields.firstMatch.appeared(timeout: Self.launchTimeout),
            "renaming starts")
        app.typeText("Ideas")
        app.tables.staticTexts["Documents"].rightClick()
        app.tables.menus.menuItems["Rename"].click()

        XCTAssertTrue(app.eventually { exists("Ideas.md") }, "the first has the name typed")
        XCTAssertTrue(exists("Documents"), "the second keeps its own")
        let field = app.tables.textFields.firstMatch
        XCTAssertTrue(field.appeared(timeout: Self.launchTimeout), "and is being renamed")
        XCTAssertEqual(field.value as? String, "Documents")
        app.typeText("Papers\r")
        XCTAssertTrue(app.eventually { exists("Papers") }, "with the name typed for it")
        XCTAssertTrue(exists("Ideas.md"))
    }

    /// A new folder made while a name is being typed is renamed next, the name typed kept.
    @MainActor
    func testANewFolderWhileANameIsTypedKeepsBothNames() throws {
        let root = try XCTUnwrap(self.root)
        func exists(_ name: String) -> Bool {
            FileManager.default.fileExists(atPath: root.appendingPathComponent(name).path)
        }
        let app = try launchApp()
        let notes = app.tables.staticTexts["Notes.md"]
        XCTAssertTrue(notes.appeared(timeout: Self.launchTimeout))
        notes.click()
        app.typeKey(.return, modifierFlags: [])
        let field = app.tables.textFields.firstMatch
        XCTAssertTrue(field.appeared(timeout: Self.launchTimeout), "renaming starts")
        app.typeText("Ideas")
        app.typeKey("n", modifierFlags: [.command, .shift])

        XCTAssertTrue(app.eventually { exists("Ideas.md") }, "the first has the name typed")
        XCTAssertTrue(app.eventually { exists("untitled folder") }, "the new folder has its own")
        XCTAssertTrue(
            app.eventually { field.exists && field.value as? String == "untitled folder" },
            "and is being renamed")
        app.typeText("Papers\r")
        XCTAssertTrue(app.eventually { exists("Papers") }, "with the name typed for it")
        XCTAssertTrue(exists("Ideas.md"))
    }

    @MainActor
    func testAFileThatArrivesLeavesTheNameBeingTyped() throws {
        let app = try launchApp()
        try checkAFileThatArrives(whileRenamingIn: app.tables, of: app)
    }

    @MainActor
    func testAFileThatArrivesLeavesTheNameBeingTypedInTheIconView() throws {
        let app = try launchApp()
        let icons = app.windows.firstMatch.descendants(matching: .any)["as Icons"].firstMatch
        XCTAssertTrue(icons.appeared(timeout: Self.launchTimeout))
        icons.click()
        try checkAFileThatArrives(whileRenamingIn: app.collectionViews, of: app)
    }

    /// Another app adds a file to the folder while a name is being typed.
    @MainActor
    private func checkAFileThatArrives(
        whileRenamingIn view: XCUIElementQuery, of app: XCUIApplication
    ) throws {
        let root = try XCTUnwrap(self.root)
        func exists(_ name: String) -> Bool {
            FileManager.default.fileExists(atPath: root.appendingPathComponent(name).path)
        }
        let notes = view.staticTexts["Notes.md"]
        XCTAssertTrue(notes.appeared(timeout: Self.launchTimeout))
        notes.click()
        app.typeKey(.return, modifierFlags: [])
        XCTAssertTrue(
            view.textFields.firstMatch.appeared(timeout: Self.launchTimeout), "renaming starts")
        app.typeText("Ide")
        try Data("new".utf8).write(to: root.appendingPathComponent("Arrived.txt"))
        // The view shows it now, or once the name is typed.
        _ = view.staticTexts["Arrived.txt"].appeared(timeout: Self.arrival)
        XCTAssertTrue(exists("Notes.md"), "half a name is not taken")
        app.typeText("as\r")
        XCTAssertTrue(app.eventually { exists("Ideas.md") }, "the whole name is")
        XCTAssertTrue(
            view.staticTexts["Arrived.txt"].appeared(timeout: Self.launchTimeout),
            "and the new file shows")
    }
}
