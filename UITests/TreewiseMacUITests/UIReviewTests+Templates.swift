import XCTest

/// The UI review's walk through folder templates (ADR 0103): `tools/build.sh uireview
/// templates`. The bar in an empty year and with missing folders, and the sheets that make
/// and save a structure.
extension UIReviewTests {
    @MainActor
    func testTemplates() throws {
        try eachAppearance(templates)
    }

    @MainActor
    private func templates(appearance: String?) throws {
        let app = try launch(appearance: appearance)
        startTrials(in: app)
        let window = app.windows.firstMatch
        app.go(to: "Administration/2028", timeout: Self.timeout)
        let bar = window.buttons["templateBarCreate"]
        XCTAssertTrue(bar.waitForExistence(timeout: Self.timeout), "an empty year offers a bar")
        review(window, as: "templates-bar-empty", appearance: appearance)
        press(bar)
        reviewSheet(of: window, as: "templates-sheet-year", appearance: appearance)
        app.go(to: "../2027", timeout: Self.timeout)
        XCTAssertTrue(bar.waitForExistence(timeout: Self.timeout), "a year lacking folders too")
        review(window, as: "templates-bar-missing", appearance: appearance)
        press(bar)
        reviewSheet(of: window, as: "templates-sheet-missing", appearance: appearance)
        app.typeKey(.upArrow, modifierFlags: .command)
        XCTAssertTrue(
            app.windows(titled: "Administration").firstMatch.waitForExistence(
                timeout: Self.timeout), "the window shows Administration")
        let year = window.tables.staticTexts["2026"]
        XCTAssertTrue(year.waitForExistence(timeout: Self.timeout))
        press(year, in: window.scrollViews.firstMatch, .rightClick)
        press(window.tables.menus.submenuItem("Save as Template…", in: "Folder Structure"))
        reviewSheet(of: window, as: "templates-sheet-save", appearance: appearance)
        try renameInAllYears(in: app, appearance: appearance)
        try lookalike(in: app, appearance: appearance)
        madeFrom(in: app, appearance: appearance)
        try follow(in: app, appearance: appearance)
    }

    /// The details pane's Follows template of a year's folder filled from a template (ADR 0141).
    @MainActor
    private func madeFrom(in app: XCUIApplication, appearance: String?) {
        let window = app.windows.firstMatch
        app.typeKey(.upArrow, modifierFlags: .command)
        let year = window.tables.staticTexts["2028"]
        XCTAssertTrue(year.waitForExistence(timeout: Self.timeout))
        press(year, in: window.scrollViews.firstMatch, .rightClick)
        let templates = window.tables.menus.submenuItem(
            "New Folders from Template", in: "Folder Structure")
        press(templates, .hover)
        press(templates.menuItems["Household Year"])
        let create = window.sheets.firstMatch.buttons["Create Folders"]
        XCTAssertTrue(create.waitForExistence(timeout: Self.timeout), "the sheet opens")
        press(create)
        press(year, in: window.scrollViews.firstMatch)
        app.typeKey("p", modifierFlags: [.command, .shift])
        XCTAssertTrue(
            window.groups["Details"].staticTexts["Follows template"].waitForExistence(
                timeout: Self.timeout), "the details pane says which template it follows")
        settleScreen()
        review(window, as: "templates-details-made-from", appearance: appearance)
        app.typeKey("p", modifierFlags: [.command, .shift])
    }

    /// Follow Template's submenu and sheet on a year made by hand, and a template's pattern
    /// edited in Settings (ADR 0198, ADR 0199).
    @MainActor
    private func follow(in app: XCUIApplication, appearance: String?) throws {
        let administration = try XCTUnwrap(root).appendingPathComponent("Administration")
        let structure = try FileManager.default.subpathsOfDirectory(
            atPath: administration.appendingPathComponent("2028").path
        ).filter { !$0.hasPrefix(".") }
        for year in 2015...2024 {
            for path in structure {
                try FileManager.default.createDirectory(
                    at: administration.appendingPathComponent("\(year)/\(path)"),
                    withIntermediateDirectories: true)
            }
        }
        let window = app.windows.firstMatch
        let year = window.tables.staticTexts["2024"]
        XCTAssertTrue(year.waitForExistence(timeout: Self.timeout), "the years made by hand show")
        press(year, in: window.scrollViews.firstMatch, .rightClick)
        let templates = window.tables.menus.submenuItem("Follow Template", in: "Folder Structure")
        press(templates, .hover)
        press(templates.menuItems["Household Year…"])
        let all = window.sheets.firstMatch.checkBoxes["checkAllFolders"]
        XCTAssertTrue(all.waitForExistence(timeout: Self.timeout), "it lists the other years")
        press(all)
        reviewSheet(of: window, as: "templates-sheet-follow", appearance: appearance)
    }

    /// The bar asking about a missing folder nearly named as one there (ADR 0139):
    /// `Insurance` in 2026 and `Insurrance` in 2027, made last so the screens before keep
    /// their folders.
    @MainActor
    private func lookalike(in app: XCUIApplication, appearance: String?) throws {
        let administration = try XCTUnwrap(root).appendingPathComponent("Administration")
        for path in ["2026/Insurance", "2027/Insurrance"] {
            try FileManager.default.createDirectory(
                at: administration.appendingPathComponent(path),
                withIntermediateDirectories: true)
        }
        let window = app.windows.firstMatch
        app.go(to: "../2027", timeout: Self.timeout)
        let ask = window.buttons["templateBarAddAnyway"]
        XCTAssertTrue(ask.waitForExistence(timeout: Self.timeout), "the bar asks about the two")
        settleScreen()
        review(window, as: "templates-bar-lookalike", appearance: appearance)
    }

    /// Rename in All Years… on 2026's Receipts (ADR 0139): as it opens, with a name that
    /// 2027 has beside its Receipts, and with a long name.
    @MainActor
    private func renameInAllYears(in app: XCUIApplication, appearance: String?) throws {
        let window = app.windows.firstMatch
        app.go(to: "2026", timeout: Self.timeout)
        let receipts = window.tables.staticTexts["Receipts"]
        XCTAssertTrue(receipts.waitForExistence(timeout: Self.timeout))
        press(receipts, in: window.scrollViews.firstMatch, .rightClick)
        press(window.tables.menus.menuItems["Rename in All Years…"])
        let sheet = window.sheets.firstMatch
        let name = sheet.textFields["renameInAllYearsName"]
        XCTAssertTrue(name.waitForExistence(timeout: Self.timeout), "the sheet opens")
        settleScreen()
        review(window, as: "templates-rename-years-open", appearance: appearance)
        for (newName, shot) in [
            ("Bills", "templates-rename-years-beside"),
            (
                "Receipts and bills of the household kept for the yearly tax return",
                "templates-rename-years-long"
            ),
        ] {
            name.typeKey("a", modifierFlags: .command)
            name.typeText(newName)
            settleScreen()
            review(window, as: shot, appearance: appearance)
        }
        press(sheet.buttons["Cancel"])
        XCTAssertTrue(sheet.waitForNonExistence(timeout: Self.timeout), "Cancel closes it")
    }

    /// Reviews the sheet that opened on `window`, then cancels it.
    @MainActor
    private func reviewSheet(of window: XCUIElement, as name: String, appearance: String?) {
        let sheet = window.sheets.firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: Self.timeout), "the sheet opens")
        settleScreen()
        review(window, as: name, appearance: appearance)
        press(sheet.buttons["Cancel"])
        XCTAssertTrue(sheet.waitForNonExistence(timeout: Self.timeout), "Cancel closes it")
    }
}
