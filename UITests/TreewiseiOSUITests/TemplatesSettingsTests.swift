import XCTest

/// Settings' Templates tab on the iPad (ADR 0143): the fixture's template listed, its tree
/// opened, a folder renamed with Insert Field and one made inside from its menu, that change
/// undone from the browser's toolbar, and a template exported and imported again, which
/// asks to replace it or keep both.
final class TemplatesSettingsTests: XCTestCase {
    private static let timeout: TimeInterval = 10

    override func setUp() async throws {
        continueAfterFailure = false
        await MainActor.run { XCUIDevice.shared.orientation = .landscapeLeft }
    }

    @MainActor
    private func openTemplate() -> XCUIApplication {
        let app = launch(state: UUID().uuidString)
        XCTAssertTrue(
            sidebar(of: app).staticTexts["Documents"].waitForExistence(timeout: Self.timeout))
        openTemplate(in: app)
        return app
    }

    @MainActor
    private func openTemplate(in app: XCUIApplication) {
        openTemplatesTab(in: app)
        let template = app.staticTexts["Household Year"].firstMatch
        XCTAssertTrue(template.waitForExistence(timeout: Self.timeout), "the template is listed")
        XCTAssertTrue(app.staticTexts["{year} · 3 folders"].exists, "with what it makes")
        template.tap()
        XCTAssertTrue(
            templateFolder("Receipts", in: app).waitForExistence(timeout: Self.timeout),
            "its tree shows")
    }

    /// Replaces the file a run before left where the exporter saves: the app asks on iOS 18,
    /// SpringBoard on iOS 27.
    @MainActor
    private func replaceAFileLeftThere(in app: XCUIApplication) {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let replace = app.buttons["Replace"].firstMatch
        let replaceThere = springboard.alerts.buttons["Replace"].firstMatch
        if replace.waitForExistence(timeout: 2) {
            replace.tap()
        } else if replaceThere.exists {
            replaceThere.tap()
        }
    }

    @MainActor
    private func openTemplatesTab(in app: XCUIApplication) {
        app.buttons["settings"].firstMatch.tap()
        let tab = app.buttons["Templates"].firstMatch
        XCTAssertTrue(tab.waitForExistence(timeout: Self.timeout), "Settings has a Templates tab")
        tab.tap()
    }

    /// Deleting a template from the list deletes it, also where Treewise's own folder has no
    /// Trash, as on the iPad: it stays gone when the list is read again.
    @MainActor
    func testATemplateSwipedAwayStaysDeleted() {
        let app = launch(state: UUID().uuidString)
        XCTAssertTrue(
            sidebar(of: app).staticTexts["Documents"].waitForExistence(timeout: Self.timeout))
        openTemplatesTab(in: app)
        let template = app.staticTexts["Household Year"].firstMatch
        XCTAssertTrue(template.waitForExistence(timeout: Self.timeout), "the template is listed")

        swipeLeft(template)
        let delete = app.buttons["Delete"].firstMatch
        if delete.waitForExistence(timeout: 2) { delete.tap() }
        XCTAssertTrue(app.eventually { !template.exists }, "deleted")
        app.buttons["General"].firstMatch.tap()
        app.buttons["Templates"].firstMatch.tap()

        XCTAssertTrue(app.staticTexts["No Templates"].waitForExistence(timeout: Self.timeout))
        XCTAssertFalse(template.exists, "still deleted when the list is read again")
    }

    @MainActor
    func testAFolderOfATemplateIsRenamedWithAField() {
        let app = openTemplate()
        templateFolder("Receipts", in: app).tap()
        let name = app.textFields["templateFolderName"]
        XCTAssertTrue(name.waitForExistence(timeout: Self.timeout), "the folder's name opens")
        app.buttons["Insert Field"].firstMatch.tap()
        let quarter = app.buttons["Each Quarter"].firstMatch
        XCTAssertTrue(quarter.waitForExistence(timeout: Self.timeout), "the fields are offered")
        quarter.tap()
        XCTAssertEqual(name.value as? String, "Receipts Q{quarter}", "the field is added")
        app.buttons["Done"].firstMatch.tap()
        XCTAssertTrue(
            templateFolder("Receipts Q{quarter}", in: app).waitForExistence(timeout: Self.timeout),
            "the tree shows the new name")
    }

    /// Edit Folder changes a folder's name pattern (ADR 0211).
    @MainActor
    func testAFoldersPatternIsChanged() {
        let app = openTemplate()
        let shown = app.staticTexts["Receipt {date} {text}"].firstMatch
        XCTAssertTrue(shown.waitForExistence(timeout: Self.timeout), "the pattern shows")
        templateFolder("Receipts", in: app).tap()
        let pattern = app.textFields["templatePatternField"]
        XCTAssertTrue(pattern.waitForExistence(timeout: Self.timeout), "it can be changed")
        XCTAssertEqual(pattern.value as? String, "Receipt {date} {text}")
        pattern.tap()
        pattern.typeText(" {")
        // Settings behind the sheet and the keyboard have a Done too.
        let done = app.navigationBars["Edit Folder"].buttons["Done"]
        XCTAssertTrue(app.eventually { !done.isEnabled }, "a brace left open is no pattern")
        pattern.typeText("year}")
        XCTAssertTrue(app.eventually { done.isEnabled })
        done.tap()
        XCTAssertTrue(
            app.staticTexts["Receipt {date} {text} {year}"].firstMatch.waitForExistence(
                timeout: Self.timeout), "the tree shows the new pattern")
        XCTAssertFalse(shown.exists)
    }

    @MainActor
    func testAFolderLosesItsPattern() {
        let app = openTemplate()
        templateFolder("Receipts", in: app).tap()
        let remove = app.buttons["removeTemplateNameSettings"].firstMatch
        XCTAssertTrue(remove.waitForExistence(timeout: Self.timeout))
        remove.tap()
        app.buttons["Done"].firstMatch.tap()
        XCTAssertTrue(
            app.eventually { !app.staticTexts["Receipt {date} {text}"].firstMatch.exists })
        XCTAssertTrue(templateFolder("Receipts", in: app).exists, "the folder stays")
    }

    /// The name field of the template's folder Receipts, typed in, its text ending in a space.
    @MainActor
    private func folderNameTypedIn() -> (XCUIApplication, XCUIElement) {
        let app = openTemplate()
        templateFolder("Receipts", in: app).tap()
        let name = app.textFields["templateFolderName"]
        XCTAssertTrue(name.waitForExistence(timeout: Self.timeout))
        name.tap()
        name.typeText(" ")
        return (app, name)
    }

    @MainActor
    func testTheKeywordBarWritesAFieldInAFoldersName() {
        let (app, name) = folderNameTypedIn()
        let start = app.buttons["keyword start"]
        XCTAssertTrue(
            start.waitForExistence(timeout: Self.timeout), "the bar is above the keyboard")
        start.tap()
        XCTAssertEqual(name.value as? String, "Receipts {")
        let year = app.buttons["keyword {year}"]
        XCTAssertTrue(year.waitForExistence(timeout: Self.timeout), "the fields are chips")
        year.tap()
        XCTAssertEqual(name.value as? String, "Receipts {year}")
        XCTAssertTrue(start.waitForExistence(timeout: Self.timeout), "the bar starts again")
    }

    @MainActor
    func testTheKeywordBarOffersADatesFormats() {
        let (app, name) = folderNameTypedIn()
        name.typeText("{d")
        let choose = app.buttons["keyword {date:…}"]
        XCTAssertTrue(choose.waitForExistence(timeout: Self.timeout), "typing narrows the chips")
        choose.tap()
        XCTAssertEqual(name.value as? String, "Receipts {date:")
        let format = app.buttons["keyword {date:yyyy-MM-dd}"]
        XCTAssertTrue(format.waitForExistence(timeout: Self.timeout), "the formats are chips")
        format.tap()
        XCTAssertEqual(name.value as? String, "Receipts {date:yyyy-MM-dd}")
    }

    @MainActor
    func testAFolderIsMadeInsideFromItsMenu() {
        let app = openTemplate()
        app.buttons["Tax"].firstMatch.press(forDuration: 1)
        app.buttons["New Folder Inside"].firstMatch.tap()
        XCTAssertTrue(
            app.buttons["untitled folder"].firstMatch.waitForExistence(timeout: Self.timeout),
            "a folder is made inside")
    }

    @MainActor
    func testAChangeToATemplateIsUndoneFromTheToolbar() {
        let app = openTemplate()
        app.buttons["Tax"].firstMatch.press(forDuration: 1)
        app.buttons["New Folder Inside"].firstMatch.tap()
        XCTAssertTrue(
            app.buttons["untitled folder"].firstMatch.waitForExistence(timeout: Self.timeout))
        app.navigationBars["Household Year"].buttons.firstMatch.tap()
        let done = app.buttons["Done"].firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: Self.timeout), "back on the list")
        done.tap()

        let undo = app.buttons["undo"].firstMatch
        XCTAssertTrue(app.eventually { undo.isHittable && undo.isEnabled }, "Undo is offered")
        undo.tap()
        openTemplate(in: app)
        XCTAssertFalse(app.buttons["untitled folder"].firstMatch.exists, "the folder is undone")
    }

    /// Exports the fixture's template to On My iPad and imports that file again: the template
    /// is here already, so Treewise asks to replace it or keep both (ADR 0141).
    @MainActor
    func testImportingATemplateThatIsHereAsksReplaceOrKeepBoth() {
        let app = openTemplate()
        app.buttons["More"].firstMatch.tap()
        app.buttons["Export…"].firstMatch.tap()
        // The exporter opens in On My iPad; a run before may have left the file there. On
        // iOS 27 it asks for a name and shows its Save only once the name field is touched;
        // on iOS 18 it has no name field and its button is Move.
        let nameField = app.textFields["DOCPicker.filenameTextField"]
        if nameField.waitForExistence(timeout: Self.timeout / 2) { nameField.tap() }
        var move = app.buttons["DOCPicker.actionButton"].firstMatch
        if !move.waitForExistence(timeout: Self.timeout / 2) {
            move = app.buttons["Move"].firstMatch
        }
        XCTAssertTrue(move.waitForExistence(timeout: Self.timeout), "the exporter opens")
        move.tap()
        replaceAFileLeftThere(in: app)
        XCTAssertTrue(app.eventually { !move.exists }, "the exporter closes")
        // The exporter covers the button until it is gone from the screen.
        let back = app.navigationBars["Household Year"].buttons["Templates"]
        XCTAssertTrue(app.eventually { back.isHittable })
        back.tap()
        let more = app.buttons["templatesMore"].firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: Self.timeout), "back on the list")
        more.tap()
        app.buttons["Import…"].firstMatch.tap()
        let file = app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH 'Household Year Folder Template'")
        ).firstMatch
        if !file.waitForExistence(timeout: Self.timeout) {
            app.staticTexts["On My iPad"].firstMatch.tap()
        }
        XCTAssertTrue(file.waitForExistence(timeout: Self.timeout), "the file exported")
        // The picker's file is a cell holding its icon and name; a tap on its name may land
        // beside the cell, so the cell itself is tapped.
        let cell = app.cells.containing(.staticText, identifier: file.label).firstMatch
        (cell.exists ? cell : file).tap()

        let keepBoth = app.buttons["Keep Both"].firstMatch
        XCTAssertTrue(
            keepBoth.waitForExistence(timeout: Self.timeout), "it asks, as the template is here")
        XCTAssertTrue(app.buttons["Replace"].firstMatch.exists)
        keepBoth.tap()
        // The copy takes a name of its own; both make the same folders.
        let listed = app.staticTexts.matching(NSPredicate(format: "label == '{year} · 3 folders'"))
        XCTAssertTrue(app.eventually { listed.count == 2 }, "both are kept")
    }
}
