import XCTest

/// Folders that follow a template: linked by hand, its pattern edited in Settings, and a
/// pattern saved to it from Suggest Names (ADR 0198, ADR 0199).
extension LaunchTests {
    private static let typedPattern = "Tax {seq}"

    /// `2023`, `2024` and `2025` with Receipts and Tax, three files in the last one's Tax.
    private func makeYears() throws {
        let root = try XCTUnwrap(self.root)
        for year in ["2023", "2024", "2025"] {
            for folder in ["Receipts", "Tax"] {
                try FileManager.default.createDirectory(
                    at: root.appendingPathComponent("\(year)/\(folder)"),
                    withIntermediateDirectories: true)
            }
        }
        for number in 1...3 {
            try Data("Tax".utf8).write(
                to: root.appendingPathComponent("2025/Tax/2025-01-0\(number) Bank.txt"))
        }
    }

    /// Follow Template on 2025, for the other years too when `others`.
    @MainActor
    private func follow(in app: XCUIApplication, others: Bool) {
        let window = app.windows.firstMatch
        let year = window.tables.staticTexts["2025"]
        XCTAssertTrue(year.appeared(timeout: Self.launchTimeout), "the years show")
        year.rightClick()
        let menu = window.tables.menus.submenuItem("Follow Template", in: "Folder Structure")
        XCTAssertTrue(menu.appeared(timeout: Self.launchTimeout), "the menu offers templates")
        menu.hover()
        menu.menuItems[Self.yearTemplate + "…"].click()
        let sheet = window.sheets.firstMatch
        let confirm = sheet.buttons["followTemplate"]
        XCTAssertTrue(confirm.appeared(timeout: Self.launchTimeout), "the sheet opens")
        XCTAssertEqual(sheet.checkBoxes["2024"].value as? Int, 0, "no other year is checked")
        if others {
            sheet.checkBoxes["checkAllFolders"].click()
            XCTAssertEqual(sheet.checkBoxes["2023"].value as? Int, 1, "one click checks all")
            XCTAssertEqual(confirm.title, "Follow for 3 Folders")
        }
        confirm.click()
        XCTAssertTrue(confirm.disappeared(timeout: Self.launchTimeout))
    }

    /// Waits until `count` years in the list have the template's mark (ADR 0206).
    @MainActor
    private func checkMarks(of count: Int, in app: XCUIApplication) {
        XCTAssertTrue(
            app.eventually {
                app.windows.firstMatch.tables.images
                    .matching(identifier: "Follows template “\(Self.yearTemplate)”").count == count
            }, "each linked year has the template's mark")
    }

    @MainActor
    func testExistingYearsFollowATemplateAndItsPatternEditedInSettings() throws {
        try seedYearTemplate()
        try makeYears()
        let app = try launchApp()
        follow(in: app, others: true)
        checkMarks(of: 3, in: app)

        let templates = openTemplatesTab(in: app)
        let tax = field("Tax", in: templates.outlines["templateTreeEditor"])
        XCTAssertTrue(tax.appeared(timeout: Self.launchTimeout), "the template's folders show")
        tax.click()
        let edit = templates.buttons["editTemplatePattern"]
        XCTAssertTrue(edit.appeared(timeout: Self.launchTimeout))
        XCTAssertEqual(edit.title, "Add Name Pattern…")
        edit.click()
        let pattern = templates.textFields["templatePatternField"]
        XCTAssertTrue(pattern.appeared(timeout: Self.launchTimeout), "the pattern can be typed")
        XCTAssertTrue(
            app.eventually {
                (templates.staticTexts["templatePatternReach"].value as? String)?
                    .contains("2023 › Tax") == true
            }, "it says which folders change along")
        pattern.click()
        pattern.typeText(Self.typedPattern + "\r")
        XCTAssertTrue(
            app.eventually {
                (templates.staticTexts["templateNameSettings"].value as? String)?
                    .contains(Self.typedPattern) == true
            }, "the line shows the pattern")
        app.typeKey("w", modifierFlags: .command)

        let window = app.windows.firstMatch
        window.tables.staticTexts["2024"].doubleClick()
        let folder = window.tables.staticTexts["Tax"]
        XCTAssertTrue(folder.appeared(timeout: Self.launchTimeout))
        folder.click()
        app.typeKey("p", modifierFlags: [.command, .shift])
        let details = window.groups["Details"]
        XCTAssertTrue(
            details.staticTexts["from template “\(Self.yearTemplate)”"].appeared(
                timeout: Self.launchTimeout), "a year made by hand has the template's pattern")
    }

    /// The sheet that made the change is gone by the time of the Undo.
    @MainActor
    func testUndoTakesFollowTemplateBack() throws {
        try seedYearTemplate()
        try makeYears()
        let app = try launchApp()
        follow(in: app, others: false)
        checkMarks(of: 1, in: app)
        waitUntilUndoable("Undo Follow Template", in: app)
        app.typeKey("z", modifierFlags: .command)
        checkMarks(of: 0, in: app)
        XCTAssertEqual(app.state, .runningForeground, "Treewise keeps running")
    }

    @MainActor
    func testUndoTakesStopFollowingBack() throws {
        try seedYearTemplate()
        try makeYears()
        let app = try launchApp()
        follow(in: app, others: false)
        checkMarks(of: 1, in: app)
        let window = app.windows.firstMatch
        window.tables.staticTexts["2025"].click()
        app.typeKey("p", modifierFlags: [.command, .shift])
        let stop = window.groups["Details"].buttons["Stop Following “\(Self.yearTemplate)”"]
        XCTAssertTrue(stop.appeared(timeout: Self.launchTimeout))
        stop.click()
        checkMarks(of: 0, in: app)
        waitUntilUndoable("Undo Stop Following", in: app)
        app.typeKey("z", modifierFlags: .command)
        checkMarks(of: 1, in: app)
        XCTAssertEqual(app.state, .runningForeground, "Treewise keeps running")
    }

    @MainActor
    func testAChangedPatternAsksForTheTemplateFirst() throws {
        try seedYearTemplate()
        try makeYears()
        let app = try launchApp()
        follow(in: app, others: false)
        let window = app.windows.firstMatch
        window.tables.staticTexts["2025"].doubleClick()
        let folder = window.tables.staticTexts["Tax"]
        XCTAssertTrue(folder.appeared(timeout: Self.launchTimeout))
        folder.doubleClick()
        let file = window.tables.staticTexts["2025-01-01 Bank.txt"]
        XCTAssertTrue(file.appeared(timeout: Self.launchTimeout))
        file.rightClick()
        window.tables.menus.submenuItem("For Selection…", in: "Suggest Names").click()
        let review = app.windows.matching(NSPredicate(format: "title BEGINSWITH 'Suggest Names'"))
            .firstMatch
        XCTAssertTrue(review.appeared(timeout: Self.launchTimeout), "the overview opens")
        usePattern(Self.typedPattern, in: review)
        let keep = review.buttons["Save Folder Settings"].firstMatch
        XCTAssertTrue(keep.appeared(timeout: Self.launchTimeout))
        keep.click()
        let question = review.sheets.firstMatch
        let save = question.buttons["savePatternToTemplate"]
        XCTAssertTrue(save.appeared(timeout: Self.launchTimeout), "it asks first")
        question.buttons["Cancel"].click()
        XCTAssertTrue(save.disappeared(timeout: Self.launchTimeout))
        XCTAssertTrue(keep.exists, "Cancel keeps nothing and leaves the overview open")
        keep.click()
        XCTAssertTrue(save.appeared(timeout: Self.launchTimeout))
        save.click()
        XCTAssertTrue(review.disappeared(timeout: Self.launchTimeout), "it is saved")

        let templates = openTemplatesTab(in: app)
        let tax = field("Tax", in: templates.outlines["templateTreeEditor"])
        XCTAssertTrue(tax.appeared(timeout: Self.launchTimeout))
        tax.click()
        XCTAssertTrue(
            app.eventually {
                (templates.staticTexts["templateNameSettings"].value as? String)?
                    .contains(Self.typedPattern) == true
            }, "the template has the pattern")
    }
}
