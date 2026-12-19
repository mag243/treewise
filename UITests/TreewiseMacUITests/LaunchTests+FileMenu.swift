import XCTest

/// The File menu holds the same items whatever is selected and whichever window is in
/// front: a reader of the menu, as VoiceOver or a UI test, reads it in parts, and an item
/// that comes or goes between two parts moves the items below it.
extension LaunchTests {
    /// How often the File menu is read in a row.
    private static let reads = 40
    private static let templateItems = [
        "New Folders from Template", "Paste Folder Structure…",
    ]
    private static let singleFolderItems = [
        "Save Folder Structure as Template…", "Copy Folder Structure",
    ]

    @MainActor
    private func count(of title: String, in menu: XCUIElement) -> Int {
        menu.menuItems.matching(NSPredicate(format: "title == %@", title)).count
    }

    @MainActor
    func testTheFileMenuShowsItsItemsOnceWhileAFolderAndAFileAreSelectedInTurn() throws {
        try Data("read me".utf8).write(
            to: try XCTUnwrap(root).appendingPathComponent("Readme.txt"))
        let app = try launchApp()
        XCTAssertTrue(app.tables.staticTexts["Readme.txt"].appeared(timeout: Self.launchTimeout))
        let file = app.menuBarItems["File"]
        for read in 1...Self.reads {
            app.tables.staticTexts[read.isMultiple(of: 2) ? "Documents" : "Readme.txt"].click()
            XCTAssertEqual(count(of: "Rename", in: file), 1, "read \(read)")
            XCTAssertEqual(count(of: "Paste Folder Structure…", in: file), 1, "read \(read)")
        }
    }

    @MainActor
    func testTheFileMenuGreysASingleFoldersItemsWhileAFileIsSelected() throws {
        try Data("read me".utf8).write(
            to: try XCTUnwrap(root).appendingPathComponent("Readme.txt"))
        let app = try launchApp()
        XCTAssertTrue(app.tables.staticTexts["Readme.txt"].appeared(timeout: Self.launchTimeout))
        let file = app.menuBarItems["File"]
        for (name, applies) in [("Readme.txt", false), ("Documents", true)] {
            app.tables.staticTexts[name].click()
            for title in Self.singleFolderItems {
                let item = file.menuItems[title]
                XCTAssertTrue(item.exists, "\(title) stays in the menu for \(name)")
                XCTAssertTrue(
                    app.eventually { item.isEnabled == applies }, "\(title) for \(name)")
            }
        }
    }

    @MainActor
    func testTheFileMenuCopiesAndPastesAFolderStructure() throws {
        let app = try launchApp()
        let window = app.windows.firstMatch
        let file = app.menuBarItems["File"]
        let documents = window.tables.staticTexts["Documents"]
        XCTAssertTrue(documents.appeared(timeout: Self.launchTimeout))
        documents.click()
        XCTAssertTrue(
            app.eventually { !file.menuItems["Paste Folder Structure…"].isEnabled },
            "nothing is copied yet")
        file.click()
        file.menuItems["Copy Folder Structure"].click()
        XCTAssertTrue(
            app.eventually { file.menuItems["Paste Folder Structure…"].isEnabled },
            "the structure copied can be pasted")
        file.click()
        file.menuItems["Paste Folder Structure…"].click()
        let sheet = window.sheets.firstMatch
        XCTAssertTrue(
            sheet.buttons["Create Folders"].appeared(timeout: Self.launchTimeout),
            "the sheet that pastes the structure opens")
        sheet.buttons["Cancel"].click()
    }

    @MainActor
    func testTheFileMenuKeepsItsTemplateItemsWhileSettingsIsInFront() throws {
        let app = try launchApp()
        let file = app.menuBarItems["File"]
        XCTAssertTrue(app.tables.staticTexts["Documents"].appeared(timeout: Self.launchTimeout))
        app.typeKey(",", modifierFlags: .command)
        XCTAssertTrue(app.windows[Self.settingsWindow].appeared(timeout: Self.launchTimeout))
        for title in Self.templateItems {
            let item = file.menuItems[title]
            XCTAssertTrue(item.exists, "\(title) stays in the menu")
            XCTAssertFalse(item.isEnabled, "\(title) has no folder to work in")
        }
        XCTAssertEqual(count(of: "Rename", in: file), 1)
    }
}
