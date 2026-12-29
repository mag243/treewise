import XCTest

/// The iPad's UI review (ADR 0115): walks the screens in landscape and portrait, in light or
/// in each appearance `UIREVIEW_APPEARANCES` names (`light,dark`), keeps a screenshot of each
/// and the findings of `UIReviewChecks` beside it. Run by `tools/build.sh iosreview`, which
/// makes the report; `iosuitest` skips this class. A finding does not fail the walk.
final class IPadReviewTests: XCTestCase {
    static let timeout: TimeInterval = 10
    /// How long a press opens a row's context menu.
    private static let longPress: TimeInterval = 1
    /// A point of the screen with nothing on it to tap, which closes a menu: above the
    /// on-screen keyboard iPadOS 27's simulator brings in with a menu, and beside the menus.
    private static let emptyPoint = CGVector(dx: 0.3, dy: 0.5)

    override func setUp() async throws {
        continueAfterFailure = false
        await MainActor.run { QuiescenceShortcut.installIfNeeded() }
    }

    // MARK: - Screens

    @MainActor
    func testStart() throws {
        try eachReviewVariant { variant in
            let app = launch(state: UUID().uuidString, fixture: false)
            XCTAssertTrue(
                app.buttons["Add Location"].firstMatch.waitForExistence(timeout: Self.timeout))
            review(app, as: "start", variant: variant)
            app.terminate()
        }
    }

    /// The sidebar with a folder out of reach, the table, the View menu, a row's context
    /// menu, the rename alert, Quick Look and Move to….
    @MainActor
    func testBrowser() throws {
        try eachReviewVariant { variant in
            let state = UUID().uuidString
            launch(state: state, fixture: true).terminate()
            let app = launch(state: state, fixture: true, removing: "Work")
            let notes = app.staticTexts["Notes.md"].firstMatch
            XCTAssertTrue(notes.waitForExistence(timeout: Self.timeout))
            review(app, as: "browser", variant: variant)

            app.buttons["View"].firstMatch.tap()
            let descending = app.buttons["Descending"].firstMatch
            XCTAssertTrue(descending.waitForExistence(timeout: Self.timeout), "the View menu")
            review(app, as: "view-menu", variant: variant)
            closeMenu(showing: descending, in: app)

            app.buttons["New Folder"].firstMatch.tap()
            let sheet = app.navigationBars["New Folder"]
            XCTAssertTrue(sheet.waitForExistence(timeout: Self.timeout))
            review(app, as: "rename", variant: variant)
            sheet.buttons["Cancel"].tap()

            notes.tap()
            XCTAssertTrue(
                app.otherElements["QLPreviewControllerView"].waitForExistence(
                    timeout: Self.timeout))
            review(app, as: "quick-look", variant: variant)
            app.terminate()

            // On iPadOS 27 an app is not reported idle while a row's menu is open, Apple's own
            // too, and each step waits a minute (ADR 0115): this is the walk's one context
            // menu, looked at last in a run of its own, which ends without closing it.
            let menuApp = launch(state: state, fixture: true, removing: "Work")
            let row = menuApp.staticTexts["Notes.md"].firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: Self.timeout))
            row.press(forDuration: Self.longPress)
            XCTAssertTrue(
                menuApp.buttons["Rename"].firstMatch.waitForExistence(timeout: Self.timeout),
                "the row's menu")
            review(menuApp, as: "context-menu", variant: variant)
            reviewMoveTo(in: menuApp, variant: variant)
            menuApp.terminate()
        }
    }

    /// Move to… from the open context menu: the folders as a tree, with the folder the file
    /// is in greyed and saying so (ADR 0180).
    @MainActor
    private func reviewMoveTo(in app: XCUIApplication, variant: String) {
        app.buttons["Move to…"].firstMatch.tap()
        XCTAssertTrue(
            app.staticTexts["Already here"].firstMatch.waitForExistence(timeout: Self.timeout),
            "the sheet with the file's own folder")
        review(app, as: "move-to", variant: variant)
    }

    /// The name overview with its coloured pattern and proposal, and the rename sheet with
    /// the proposals beneath the name (ADR 0129, 0130).
    @MainActor
    func testNames() throws {
        try eachReviewVariant { variant in
            let app = launch(state: UUID().uuidString, fixture: true)
            // The app opens at the first location, Documents; in portrait the sidebar hides.
            let notes = app.staticTexts["Notes.md"].firstMatch
            XCTAssertTrue(notes.waitForExistence(timeout: Self.timeout))

            perform("Suggest Names…", on: "Notes.md", in: app)
            let proposal = app.textFields["proposal-Notes.md"].firstMatch
            XCTAssertTrue(proposal.waitForExistence(timeout: Self.timeout))
            review(app, as: "name-overview", variant: variant)
            app.navigationBars.buttons["Cancel"].firstMatch.tap()
            toolbarButton("Done", in: app).tap()

            XCTAssertTrue(notes.waitForExistence(timeout: Self.timeout))
            perform("Rename with Suggestions…", on: "Notes.md", in: app)
            XCTAssertTrue(
                app.buttons["suggestion-0"].waitForExistence(timeout: Self.timeout))
            app.buttons["suggestion-0"].tap()
            review(app, as: "rename-suggestions", variant: variant)
            app.terminate()
        }
    }

    /// Settings with its cloud drives, file icons, saved patterns and About, and the sidebar
    /// with a favorite (ADR 0130, 0131, 0144, 0151).
    @MainActor
    func testSettings() throws {
        try eachReviewVariant { variant in
            let app = launch(state: UUID().uuidString, fixture: true, cloudDrives: true)
            let projects = app.staticTexts["Projects"].firstMatch
            XCTAssertTrue(projects.waitForExistence(timeout: Self.timeout))
            perform("Add to Favorites", on: "Projects", in: app)
            toolbarButton("Done", in: app).tap()
            review(app, as: "favorites", variant: variant)

            readCloudLists(in: app)
            openSettings(in: app)
            let look = app.buttons["fileIconLook"].firstMatch
            XCTAssertTrue(look.waitForExistence(timeout: Self.timeout))
            review(app, as: "general", variant: variant)
            let start = app.buttons["Start Syncing from This iPad"].firstMatch
            scroll(to: start, in: app)
            // One drive starts syncing from here, so the list shows a drive that takes
            // part beside one that waits for a Mac.
            start.tap()
            app.buttons["Create Folder"].firstMatch.tap()
            XCTAssertTrue(
                app.switches["Documents"].firstMatch.waitForExistence(timeout: Self.timeout),
                "the drive takes part")
            review(app, as: "general-sync", variant: variant)
            scroll(to: look, up: true, in: app)
            look.tap()
            let looks = app.navigationBars["File Icons"]
            XCTAssertTrue(looks.waitForExistence(timeout: Self.timeout))
            review(app, as: "file-icons", variant: variant)
            looks.buttons.firstMatch.tap()
            XCTAssertTrue(look.waitForExistence(timeout: Self.timeout))
            app.buttons["Names"].firstMatch.tap()
            let saved = app.buttons["savedPatterns"].firstMatch
            XCTAssertTrue(saved.waitForExistence(timeout: Self.timeout))
            review(app, as: "settings", variant: variant)
            saved.tap()
            review(app, as: "saved-patterns", variant: variant)
            app.buttons["About"].firstMatch.tap()
            XCTAssertTrue(
                app.staticTexts["Treewise"].firstMatch.waitForExistence(timeout: Self.timeout))
            review(app, as: "about", variant: variant)
            app.terminate()
        }
    }

    /// Has the cloud drives' folders read, where the sidebar shows its field, so that Settings
    /// counts them (ADR 0218).
    @MainActor
    private func readCloudLists(in app: XCUIApplication) {
        let field = app.textFields["goToFolderField"].firstMatch
        guard field.exists, field.isHittable else { return }
        field.tap()
        field.typeText("photos")
        XCTAssertTrue(
            app.buttons["goToFolder-Photos"].firstMatch.waitForExistence(timeout: Self.timeout))
        app.buttons["Cancel"].firstMatch.tap()
    }

    /// The folder templates (ADR 0143, M6e): Settings' Templates tab, a template's tree and
    /// its folder renamed, from a folder's Folder Structure ▸ Save as Template… and New
    /// Folders from Template, and Rename in All Years… in the year's folder made.
    @MainActor
    func testTemplates() throws {
        try eachReviewVariant { variant in
            let app = launch(state: UUID().uuidString, fixture: true)
            XCTAssertTrue(
                app.staticTexts["Archive"].firstMatch.waitForExistence(timeout: Self.timeout))
            perform("Folder Structure", on: "Archive", in: app)
            app.buttons["Save as Template…"].firstMatch.tap()
            let save = app.navigationBars["Save as Template"]
            XCTAssertTrue(save.waitForExistence(timeout: Self.timeout))
            review(app, as: "save-template", variant: variant)
            save.buttons["Cancel"].tap()

            toolbarButton("Actions", in: app).tap()
            app.buttons["Folder Structure"].firstMatch.tap()
            app.buttons["New Folders from Template"].firstMatch.tap()
            app.buttons["Household Year"].firstMatch.tap()
            let make = app.buttons["Create Folders"].firstMatch
            XCTAssertTrue(make.waitForExistence(timeout: Self.timeout))
            settleScreen()
            review(app, as: "new-folders", variant: variant)
            make.tap()
            toolbarButton("Done", in: app).tap()
            reviewRenameInAllYears(in: app, variant: variant)

            reviewTemplateSettings(in: app, variant: variant)
            app.terminate()
        }
    }

    // MARK: - Looking

    /// Settings' templates, a template's tree, a folder's name and the keywords above the
    /// keyboard as a brace is typed in it (ADR 0157).
    @MainActor
    private func reviewTemplateSettings(in app: XCUIApplication, variant: String) {
        openSettings(in: app)
        app.buttons["Templates"].firstMatch.tap()
        let template = app.staticTexts["Household Year"].firstMatch
        XCTAssertTrue(template.waitForExistence(timeout: Self.timeout))
        review(app, as: "templates", variant: variant)
        template.tap()
        let receipts = templateFolder("Receipts", in: app)
        XCTAssertTrue(receipts.waitForExistence(timeout: Self.timeout))
        review(app, as: "template-tree", variant: variant)
        receipts.tap()
        let name = app.textFields["templateFolderName"]
        XCTAssertTrue(name.waitForExistence(timeout: Self.timeout))
        settleScreen()
        review(app, as: "template-folder-name", variant: variant)
        name.tap()
        name.typeText(" {")
        XCTAssertTrue(
            app.buttons["keyword {year}"].waitForExistence(timeout: Self.timeout),
            "the bar shows the keywords")
        settleScreen()
        review(app, as: "template-folder-keywords", variant: variant)
    }

    /// Rename in All Years… on Tax in the year's folder New Folders from Template made in
    /// Archive, with a new name typed.
    @MainActor
    private func reviewRenameInAllYears(in app: XCUIApplication, variant: String) {
        app.staticTexts["Archive"].firstMatch.tap()
        let year = app.staticTexts.matching(NSPredicate(format: "label MATCHES '^[0-9]{4}$'"))
            .firstMatch
        XCTAssertTrue(year.waitForExistence(timeout: Self.timeout))
        year.tap()
        perform("Rename in All Years…", on: "Tax", in: app)
        let name = app.textFields["renameInAllYearsName"]
        XCTAssertTrue(name.waitForExistence(timeout: Self.timeout))
        name.tap()
        // Return puts the keyboard away: on iPadOS 27 its bar keeps the app from coming to
        // rest while it shows.
        name.typeText("es\n")
        settleScreen()
        review(app, as: "rename-in-all-years", variant: variant)
        app.buttons["Cancel"].firstMatch.tap()
        toolbarButton("Done", in: app).tap()
    }

    /// Opens Settings from the sidebar's gear; in portrait the sidebar, with the gear, shows
    /// over the folder when asked.
    @MainActor
    private func openSettings(in app: XCUIApplication) {
        if !app.buttons["settings"].firstMatch.isHittable {
            // The system's button: named ToggleSidebar on iOS 18, only labelled on 27.
            app.buttons.matching(
                NSPredicate(format: "identifier == 'ToggleSidebar' OR label == 'Show Sidebar'")
            ).firstMatch.tap()
        }
        app.buttons["settings"].firstMatch.tap()
    }

    /// Closes the menu that shows `item`, and checks it is gone. Where it stays, what the
    /// app showed is kept with the failure, to tell what the tap landed on.
    @MainActor
    private func closeMenu(showing item: XCUIElement, in app: XCUIApplication) {
        app.coordinate(withNormalizedOffset: Self.emptyPoint).tap()
        let closed = app.eventually { !item.exists }
        if !closed {
            let shown = XCTAttachment(string: app.debugDescription)
            shown.name = "what the app showed while the menu stayed"
            shown.lifetime = .keepAlways
            add(shown)
        }
        XCTAssertTrue(closed, "the menu closed")
        settleScreen()
    }

    /// Performs a row's command as Select and the toolbar's Actions menu offer it, with the
    /// same commands as the row's context menu (ADR 0115). Selecting starts here; the caller
    /// ends it with Done.
    @MainActor
    private func perform(_ command: String, on name: String, in app: XCUIApplication) {
        toolbarButton("Select", in: app).tap()
        let row = app.staticTexts[name].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: Self.timeout))
        row.tap()
        toolbarButton("Actions", in: app).tap()
        let item = app.buttons[command].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: Self.timeout), "\(command) in Actions")
        item.tap()
    }

    /// A button of the folder's toolbar, from its overflow menu where the toolbar has no room
    /// for it, as on the 11-inch iPad in portrait.
    @MainActor
    private func toolbarButton(_ label: String, in app: XCUIApplication) -> XCUIElement {
        let button = app.buttons[label].firstMatch
        // A moment for the bar to show it: the pause in place of the idle wait is short.
        if button.waitForExistence(timeout: QuiescenceShortcut.pause * 2) { return button }
        app.buttons["OverflowBarButtonItem"].firstMatch.tap()
        XCTAssertTrue(button.waitForExistence(timeout: Self.timeout), "\(label) in the overflow")
        return button
    }
}
