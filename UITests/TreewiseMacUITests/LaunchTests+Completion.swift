import XCTest

/// Completing keywords while a pattern is typed (ADR 0156): the list under `{` in Settings ›
/// Commands, Settings › Names and a template's folder name.
extension LaunchTests {
    /// Opens Settings at `tab`.
    @MainActor
    private func openSettings(at tab: String) throws -> (XCUIApplication, XCUIElement) {
        let app = try launchApp()
        XCTAssertTrue(app.tables.staticTexts["Notes.md"].appeared(timeout: Self.launchTimeout))
        app.typeKey(",", modifierFlags: .command)
        let settings = app.windows[Self.settingsWindow]
        let button = settings.toolbars.buttons[tab]
        XCTAssertTrue(button.appeared(timeout: Self.launchTimeout))
        button.click()
        return (app, settings)
    }

    /// A new command's field in Settings › Commands, focused.
    @MainActor
    private func commandField() throws -> (XCUIApplication, XCUIElement) {
        let (app, settings) = try openSettings(at: "Commands")
        settings.buttons["Add Command"].click()
        let field = settings.textFields["Command"]
        field.click()
        return (app, field)
    }

    @MainActor
    func testABraceListsTheKeywordsAndReturnTakesOne() throws {
        let (app, field) = try commandField()
        field.typeText("cd {pa")
        let list = app.tables["Keywords"]
        XCTAssertTrue(list.appeared(timeout: Self.launchTimeout), "the list opens under the brace")
        XCTAssertEqual(list.tableRows.count, 3, "narrowed to the paths")
        field.typeKey(.return, modifierFlags: [])
        XCTAssertEqual(field.value as? String, "cd {folder:path}")
        XCTAssertFalse(list.exists, "taken, the list closes")
    }

    @MainActor
    func testAKeywordWithFormatsIsTakenAsItIsFirst() throws {
        let (app, field) = try commandField()
        field.typeText("{d")
        XCTAssertTrue(app.tables["Keywords"].appeared(timeout: Self.launchTimeout))
        field.typeKey(.return, modifierFlags: [])
        XCTAssertEqual(field.value as? String, "{date}")
    }

    @MainActor
    func testTheSecondRowListsTheFormats() throws {
        let (app, field) = try commandField()
        field.typeText("{d")
        let list = app.tables["Keywords"]
        XCTAssertTrue(list.appeared(timeout: Self.launchTimeout))
        field.typeKey(.downArrow, modifierFlags: [])
        field.typeKey(.return, modifierFlags: [])
        XCTAssertEqual(field.value as? String, "{date:")
        XCTAssertTrue(list.appeared(timeout: Self.launchTimeout), "the formats are listed")
        field.typeKey(.return, modifierFlags: [])
        XCTAssertEqual(field.value as? String, "{date:yyyy-MM-dd}")
    }

    @MainActor
    func testEscapeClosesTheList() throws {
        let (app, field) = try commandField()
        field.typeText("{f")
        let list = app.tables["Keywords"]
        XCTAssertTrue(list.appeared(timeout: Self.launchTimeout))
        field.typeKey(.escape, modifierFlags: [])
        XCTAssertFalse(list.exists)
        XCTAssertEqual(field.value as? String, "{f", "what was typed stays")
    }

    @MainActor
    func testTextWithoutABraceOpensNothing() throws {
        let (app, field) = try commandField()
        field.typeText("claude --continue")
        XCTAssertFalse(app.tables["Keywords"].exists)
    }

    @MainActor
    func testASavedPatternCompletesTreewisesFields() throws {
        let (app, settings) = try openSettings(at: "Names")
        let field = settings.textFields["Pattern"]
        XCTAssertTrue(field.appeared(timeout: Self.launchTimeout))
        field.click()
        field.typeKey(.rightArrow, modifierFlags: .command)
        field.typeText(" {fo")
        XCTAssertTrue(app.tables["Keywords"].appeared(timeout: Self.launchTimeout))
        field.typeKey(.return, modifierFlags: [])
        XCTAssertTrue((field.value as? String)?.hasSuffix(" {folder}") == true)
    }

    @MainActor
    func testAnAddOnsPatternCompletesItsFieldsByAClick() throws {
        _ = try makeHolidayFolder()
        let app = try launchApp()
        let review = try openReview(of: Self.oddName, in: app)
        let header = review.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Add-ons'"))
            .firstMatch
        XCTAssertTrue(header.appeared(timeout: Self.launchTimeout))
        if header.label.hasPrefix("Add-ons:") { header.click() }
        let change = review.links["Change"].firstMatch
        XCTAssertTrue(change.appeared(timeout: Self.launchTimeout))
        change.click()
        let field = review.textFields.firstMatch
        XCTAssertTrue(field.appeared(timeout: Self.launchTimeout))
        field.click()
        field.typeKey(.rightArrow, modifierFlags: .command)
        field.typeText(" {fo")
        let list = app.tables["Keywords"]
        XCTAssertTrue(list.appeared(timeout: Self.launchTimeout), "the add-on's fields are listed")
        // The list is a panel that never takes the focus, which XCUITest counts as not
        // hittable; the click goes to the row's own place, as the pointer's would.
        list.tableRows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .click()
        XCTAssertTrue(
            app.eventually { (field.value as? String)?.hasSuffix(" {folder}") == true },
            "a click takes the row")
        XCTAssertFalse(list.exists)
    }
}
