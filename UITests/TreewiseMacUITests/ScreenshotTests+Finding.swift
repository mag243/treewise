import XCTest

/// The screenshots of finding a folder or a file by a piece of its name (ADR 0202, 0205).
extension ScreenshotTests {
    @MainActor func testGoToFolderLight() throws { try goToFolder(dark: false) }
    @MainActor func testGoToFolderDark() throws { try goToFolder(dark: true) }
    @MainActor func testSearchLight() throws { try search(dark: false) }
    @MainActor func testSearchDark() throws { try search(dark: true) }

    /// Go to Folder over the window, with the folder opened before first and others
    /// by a piece of their name.
    @MainActor
    private func goToFolder(dark: Bool) throws {
        let app = try launch(dark: dark)
        go(to: "Documents/Administration/2026/Tax", in: app)
        go(to: "../../../Invoices", in: app)
        app.typeKey("g", modifierFlags: [.command, .shift])
        let panel = app.descendants(matching: .any)["goToFolder"].firstMatch
        XCTAssertTrue(panel.waitForExistence(timeout: Self.timeout), "the field comes")
        app.typeText("tax")
        let rows = panel.buttons.matching(identifier: "goToFolderRow")
        XCTAssertTrue(
            app.eventually { rows.count == 3 }, "the folder opened before and two others")
        settleScene()
        // The field is a window of its own, so the screen beneath the main window has both.
        let window = try XCTUnwrap(
            app.windows.allElementsBoundByIndex.max { $0.frame.width < $1.frame.width })
        keepImage(
            try crop(XCUIScreen.main.screenshot(), to: window.frame),
            as: name("10-go-to-folder", dark: dark))
    }

    /// PDFs with a word in their name, found in the subfolders of Documents.
    @MainActor
    private func search(dark: Bool) throws {
        let app = try launch(dark: dark)
        go(to: "Documents", in: app)
        let window = app.windows.firstMatch
        app.typeKey("f", modifierFlags: .command)
        let subfolders = window.checkBoxes["searchSubfolders"]
        XCTAssertTrue(subfolders.waitForExistence(timeout: Self.timeout), "the bar comes")
        window.searchFields.firstMatch.typeText("2026")
        subfolders.click()
        window.popUpButtons["searchKind"].click()
        app.typeKey(.downArrow, modifierFlags: [])
        app.typeKey(.downArrow, modifierFlags: [])
        app.typeKey(.return, modifierFlags: [])
        let found = window.tables.staticTexts["Home insurance 2026.pdf"]
        XCTAssertTrue(found.waitForExistence(timeout: Self.timeout), "found two folders down")
        XCTAssertTrue(
            window.tables.staticTexts["Budget 2026.xlsx"].waitForNonExistence(
                timeout: Self.timeout), "PDFs only")
        found.click()
        settleScene()
        keep(window.screenshot(), as: name("11-search", dark: dark))
    }
}
