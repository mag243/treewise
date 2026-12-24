import XCTest

/// Searching in the subfolders, with filters (ADR 0202).
extension LaunchTests {
    /// Starts the app on invoices two folders down and a photo beside them.
    @MainActor
    private func launchWithInvoices() throws -> (XCUIApplication, XCUIElement) {
        let root = try XCTUnwrap(self.root)
        let folder = root.appendingPathComponent("Projects/Acme/Invoices")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for name in ["2025-03 Invoice Acme.pdf", "2025-04 Invoice Acme.pdf", "Photo Acme.jpg"] {
            try Data("invented".utf8).write(to: folder.appendingPathComponent(name))
        }
        let app = try launchApp()
        let window = app.windows.firstMatch
        XCTAssertTrue(window.tables.staticTexts["Notes.md"].appeared(timeout: Self.launchTimeout))
        return (app, window)
    }

    /// Turns Subfolders on in the bar, which comes with the keyboard in the search field.
    @MainActor
    private func searchSubfolders(for text: String, in window: XCUIElement, app: XCUIApplication) {
        app.typeKey("f", modifierFlags: .command)
        let subfolders = window.checkBoxes["searchSubfolders"]
        XCTAssertTrue(subfolders.appeared(timeout: Self.launchTimeout), "the bar comes")
        if subfolders.value as? Int != 1 { subfolders.click() }
        window.searchFields.firstMatch.typeText(text)
    }

    @MainActor
    func testFindsFilesInSubfoldersAndGoesToThemAndBack() throws {
        let (app, window) = try launchWithInvoices()
        searchSubfolders(for: "invoice 2025", in: window, app: app)
        let list = window.tables.firstMatch
        let march = list.staticTexts["2025-03 Invoice Acme.pdf"]
        XCTAssertTrue(march.appeared(timeout: Self.launchTimeout), "found two folders down")
        XCTAssertTrue(list.staticTexts["Projects ▸ Acme ▸ Invoices"].firstMatch.exists)
        XCTAssertFalse(list.staticTexts["Photo Acme.jpg"].exists, "every word has to be there")

        march.rightClick()
        app.menuItems["Show in Enclosing Folder"].click()
        XCTAssertTrue(
            list.staticTexts["Photo Acme.jpg"].appeared(timeout: Self.launchTimeout),
            "the folder shows all it holds")
        XCTAssertTrue(
            app.eventually { !window.checkBoxes["searchSubfolders"].exists }, "without the search")

        app.typeKey("[", modifierFlags: .command)
        XCTAssertTrue(app.eventually { !list.staticTexts["Photo Acme.jpg"].exists })
        XCTAssertTrue(march.exists, "Back returns to the results")
        XCTAssertEqual(window.searchFields.firstMatch.value as? String, "invoice 2025")
    }

    @MainActor
    func testFiltersByKindAndClearsWithEscape() throws {
        let (app, window) = try launchWithInvoices()
        searchSubfolders(for: "acme", in: window, app: app)
        let list = window.tables.firstMatch
        let photo = list.staticTexts["Photo Acme.jpg"]
        let march = list.staticTexts["2025-03 Invoice Acme.pdf"]
        XCTAssertTrue(march.appeared(timeout: Self.launchTimeout))
        window.popUpButtons["searchKind"].click()
        app.menuItems["Image"].click()
        XCTAssertTrue(app.eventually { photo.exists && !march.exists }, "only the photo")

        window.searchFields.firstMatch.click()
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(
            list.staticTexts["Notes.md"].appeared(timeout: Self.launchTimeout),
            "Escape takes away the text and the filter")
    }

    @MainActor
    func testTheSearchBarGoesWhenNothingIsAsked() throws {
        let (app, window) = try launchWithInvoices()
        let subfolders = window.checkBoxes["searchSubfolders"]
        XCTAssertFalse(subfolders.exists)
        app.typeKey("f", modifierFlags: .command)
        XCTAssertTrue(subfolders.appeared(timeout: Self.launchTimeout))
        window.tables.staticTexts["Notes.md"].click()
        XCTAssertTrue(app.eventually { !subfolders.exists }, "left empty, it goes")
    }
}
