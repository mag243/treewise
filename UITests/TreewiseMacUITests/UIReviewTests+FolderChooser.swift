import XCTest

/// The window that chooses a folder in the UI review (ADR 0103, 0204): with two lists, with
/// what the field finds, afterwards with the note, and with places beside one list, in three
/// languages and with long names.
extension UIReviewTests {
    private static let longFile =
        "Letter to the Housing Association about the maintenance of the roof and the gutters.txt"

    @MainActor
    func testFolderChooser() throws {
        let root = try XCTUnwrap(root)
        try Data("invented".utf8).write(to: root.appendingPathComponent(Self.longFile))
        for language in ["en", "nl", "de"] {
            let app = try launch(appearance: nil, with: ["-AppleLanguages", "(\(language))"])
            let window = app.windows.firstMatch
            let field = window.sheets.searchFields["folderChooserField"]
            openChooser(for: "Notes.md", in: window)
            XCTAssertTrue(field.waitForExistence(timeout: Self.timeout), "the sheet opens")
            settleScreen()
            review(window, as: "folder-chooser-move-\(language)", appearance: nil)
            press(field)
            settleScreen()
            review(window, as: "folder-chooser-recent-\(language)", appearance: nil)
            app.typeText("taxes")
            settleScreen()
            review(window, as: "folder-chooser-found-\(language)", appearance: nil)
            app.typeKey(.return, modifierFlags: [])
            XCTAssertTrue(field.waitForNonExistence(timeout: Self.timeout), "it is moved")
            settleScreen()
            review(window, as: "folder-chooser-note-\(language)", appearance: nil)
            app.typeKey("z", modifierFlags: .command)
            settleScreen()
            reviewChoosing(in: app, language: language)
            app.terminate()
        }
    }

    /// Move to ▸ Choose Folder…, the last item of the submenu, by its place in any language.
    @MainActor
    private func openChooser(for name: String, in window: XCUIElement) {
        press(window.tables.staticTexts[name], in: window.scrollViews.firstMatch, .rightClick)
        let submenu = window.tables.menus.menuItems["moveTo"]
        XCTAssertTrue(submenu.waitForExistence(timeout: Self.timeout), "the menu opens")
        submenu.hover()
        let choose = window.tables.menus.menuItems["chooseFolder"].firstMatch
        XCTAssertTrue(choose.waitForExistence(timeout: Self.timeout), "it can be chosen")
        choose.click()
    }

    /// Settings › General asks where new windows open.
    @MainActor
    private func reviewChoosing(in app: XCUIApplication, language: String) {
        app.typeKey(",", modifierFlags: .command)
        let settings = app.windows[Self.settingsWindow]
        XCTAssertTrue(settings.waitForExistence(timeout: Self.timeout), "Settings opens")
        settleScreen()
        press(settings.buttons["chooseStartFolder"])
        XCTAssertTrue(
            settings.sheets.searchFields["folderChooserField"]
                .waitForExistence(timeout: Self.timeout), "the sheet opens")
        settleScreen()
        review(settings, as: "folder-chooser-choose-\(language)", appearance: nil)
    }
}
