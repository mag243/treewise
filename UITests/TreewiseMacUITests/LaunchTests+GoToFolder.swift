import XCTest

/// Go to Folder: a piece of a name opens any folder (ADR 0205).
extension LaunchTests {
    /// Starts the app beside two folders Invoices, two years apart, two folders down.
    @MainActor
    private func launchWithYears() throws -> XCUIApplication {
        let root = try XCTUnwrap(self.root)
        for year in ["2025", "2026"] {
            let folder = root.appendingPathComponent("Projects/\(year)/Invoices")
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try Data("invented".utf8).write(to: folder.appendingPathComponent("\(year).txt"))
        }
        let app = try launchApp()
        XCTAssertTrue(
            app.windows.firstMatch.tables.staticTexts["Notes.md"]
                .appeared(timeout: Self.launchTimeout))
        return app
    }

    /// Opens the field with its keys and types `text`.
    @MainActor
    private func goToFolder(typing text: String, in app: XCUIApplication) -> XCUIElement {
        app.typeKey("g", modifierFlags: [.command, .shift])
        let field = app.textFields["goToFolderField"]
        XCTAssertTrue(field.appeared(timeout: Self.launchTimeout), "the field comes")
        app.typeText(text)
        return field
    }

    @MainActor
    private func row(_ start: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(identifier: "goToFolderRow")
            .matching(NSPredicate(format: "label BEGINSWITH %@", start)).firstMatch
    }

    @MainActor
    func testPiecesOfANameOpenAFolderWhichIsRecentFromThenOn() throws {
        let app = try launchWithYears()
        let field = goToFolder(typing: "26 inv", in: app)
        XCTAssertTrue(row("Invoices, ", in: app).appeared(timeout: Self.launchTimeout))
        app.typeKey(.return, modifierFlags: [])
        let list = app.windows.firstMatch.tables.firstMatch
        XCTAssertTrue(
            list.staticTexts["2026.txt"].appeared(timeout: Self.launchTimeout),
            "Return opens the folder")
        XCTAssertTrue(app.eventually { !field.exists }, "and the field goes")

        app.typeKey("[", modifierFlags: .command)
        XCTAssertTrue(list.staticTexts["Notes.md"].appeared(timeout: Self.launchTimeout))
        _ = goToFolder(typing: "", in: app)
        XCTAssertTrue(
            row("Invoices, ", in: app).appeared(timeout: Self.launchTimeout),
            "before typing the folder is among the recent ones")
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(app.eventually { !field.exists }, "Escape closes the field")
        XCTAssertTrue(list.staticTexts["Notes.md"].exists, "and goes nowhere")
    }

    @MainActor
    func testTheArrowsChooseAndCommandReturnOpensATab() throws {
        let app = try launchWithYears()
        _ = goToFolder(typing: "invoices", in: app)
        XCTAssertTrue(row("Invoices, ", in: app).appeared(timeout: Self.launchTimeout))
        let rows = app.buttons.matching(identifier: "goToFolderRow")
        XCTAssertTrue(app.eventually { rows.count == 2 }, "both years are found")
        let second = rows.element(boundBy: 1)
        app.typeKey(.downArrow, modifierFlags: [])
        XCTAssertTrue(app.eventually { second.isSelected }, "the arrow marks the next one")
        let year = second.label.contains("2026") ? "2026.txt" : "2025.txt"
        app.typeKey(.return, modifierFlags: .command)
        XCTAssertTrue(
            app.windows.firstMatch.tables.staticTexts[year].appeared(timeout: Self.launchTimeout))
        XCTAssertEqual(app.windows.firstMatch.tabs.count, 2, "beside the first tab")
    }

    @MainActor
    func testAClickOpensAFolderAndNothingFoundIsSaid() throws {
        let app = try launchWithYears()
        let field = goToFolder(typing: "zzz", in: app)
        XCTAssertTrue(
            app.staticTexts["No folder for “zzz”"].appeared(timeout: Self.launchTimeout))
        app.typeKey("a", modifierFlags: .command)
        app.typeText("2025")
        let year = row("2025, ", in: app)
        XCTAssertTrue(year.appeared(timeout: Self.launchTimeout))
        year.click()
        XCTAssertTrue(
            app.windows.firstMatch.tables.staticTexts["Invoices"]
                .appeared(timeout: Self.launchTimeout), "a click opens the folder")
        XCTAssertTrue(app.eventually { !field.exists })
    }
}
