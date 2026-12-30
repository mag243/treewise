import XCTest

/// What the iPad's UI tests share (ADR 0114): a run in a state of its own, with the fixture's
/// folders `Documents` and `Work` added, and the elements they look for.
extension XCTestCase {
    /// Starts Treewise in the state `name`, with the fixture's folders unless `fixture` is
    /// false, after removing the fixture folder `removing`, and with `recentTarget`, a path in
    /// the fixture, among Move to's recent targets (ADR 0147); with `samplesInDocuments`, the
    /// sample files are made where a user's are, in the app's Documents folder (ADR 0178);
    /// with `dark`, or in the UI review's dark variant, the app shows in dark mode.
    @MainActor
    func launch(
        state name: String, fixture: Bool = true, removing: String? = nil,
        recentTarget: String? = nil, samplesInDocuments: Bool = false, dark: Bool = false,
        cloudDrives: Bool = false, slowFolder: String? = nil, readOnly: String? = nil
    ) -> XCUIApplication {
        QuiescenceShortcut.installIfAsked()
        let app = XCUIApplication()
        app.launchArguments = [
            "-TreewiseTestState", name, "-TreewiseTestFixture", fixture ? "YES" : "NO",
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
        ]
        if samplesInDocuments {
            app.launchArguments += ["-TreewiseTestSamplesInDocuments", "YES"]
        }
        if cloudDrives { app.launchArguments += ["-TreewiseTestCloudDrives", "YES"] }
        if let slowFolder { app.launchArguments += ["-TreewiseTestSlowFolder", slowFolder] }
        if let readOnly { app.launchArguments += ["-TreewiseTestReadOnly", readOnly] }
        if let removing { app.launchArguments += ["-TreewiseTestRemove", removing] }
        if let recentTarget {
            app.launchArguments += ["-TreewiseTestRecentTarget", recentTarget]
        }
        if dark || UIReviewWalk.appearance == "dark" {
            app.launchArguments += ["-TreewiseTestAppearance", "dark"]
        }
        app.launch()
        return app
    }

    /// A name in the folder's table, which reports each name twice to the tests.
    @MainActor
    func row(_ name: String, in app: XCUIApplication) -> XCUIElement {
        app.staticTexts[name].firstMatch
    }

    /// Drags a finger across the whole of `element` from right to left: a full swipe, which
    /// performs a row's first swipe action at once on iOS 27 and shows its buttons on iOS 18.
    /// XCUITest's own swipe finds no visible frame for the sidebar's rows on iOS 18.
    @MainActor
    func swipeLeft(_ element: XCUIElement) {
        let start = element.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5))
        let end = element.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: end)
    }

    /// Scrolls the screen in front, down or up, until `element` can be tapped: a form makes
    /// its rows only near where it shows.
    @MainActor
    func scroll(to element: XCUIElement, up: Bool = false, in app: XCUIApplication) {
        let (from, to) = up ? (0.4, 0.65) : (0.65, 0.4)
        for _ in 0..<8 where !(element.exists && element.isHittable) {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: from)).press(
                forDuration: 0.05,
                thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: to)))
        }
        XCTAssertTrue(element.isHittable, "scrolled to")
    }

    @MainActor
    func sidebar(of app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)["locations"].firstMatch
    }
}

extension XCTestCase {
    /// Makes the folders of the fixture's template Household Year in the folder `name` of the
    /// list, opens that folder, and gives the row of the year's folder.
    @MainActor
    func makeHouseholdYear(in name: String, of app: XCUIApplication) -> XCUIElement {
        let timeout: TimeInterval = 10
        XCTAssertTrue(row(name, in: app).waitForExistence(timeout: timeout))
        row(name, in: app).press(forDuration: 1)
        let structure = app.buttons["Folder Structure"].firstMatch
        XCTAssertTrue(structure.waitForExistence(timeout: timeout), "the folder's menu")
        structure.tap()
        app.buttons["New Folders from Template"].firstMatch.tap()
        app.buttons["Household Year"].firstMatch.tap()
        let create = app.buttons["Create Folders"].firstMatch
        XCTAssertTrue(create.waitForExistence(timeout: timeout), "the sheet opens")
        create.tap()
        row(name, in: app).tap()
        let year = app.staticTexts.matching(NSPredicate(format: "label MATCHES '^[0-9]{4}$'"))
            .firstMatch
        XCTAssertTrue(year.waitForExistence(timeout: timeout), "the year's folder is made")
        return year
    }

    /// Makes the folder `name` in the folder shown, with the toolbar's New Folder or, where
    /// the width is compact, the one menu's.
    @MainActor
    func addFolder(_ name: String, in app: XCUIApplication) {
        let more = app.buttons["moreMenu"].firstMatch
        if more.exists { more.tap() }
        app.buttons["New Folder"].firstMatch.tap()
        let sheet = app.navigationBars["New Folder"]
        XCTAssertTrue(sheet.waitForExistence(timeout: 10))
        app.textFields["name"].typeText(name)
        sheet.buttons["Create"].tap()
        XCTAssertTrue(row(name, in: app).waitForExistence(timeout: 10), "\(name) is made")
    }

    /// Opens Settings' Templates tab.
    @MainActor
    func openTemplatesTab(in app: XCUIApplication) {
        app.buttons["settings"].firstMatch.tap()
        let tab = app.buttons["Templates"].firstMatch
        XCTAssertTrue(tab.waitForExistence(timeout: 10), "Settings has a Templates tab")
        tab.tap()
    }

    /// A folder of the template shown in Settings; its row reads its name and, below it, its pattern.
    @MainActor
    func templateFolder(_ name: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(
            NSPredicate(format: "label == %@ OR label BEGINSWITH %@", name, name + ",")
        ).firstMatch
    }

    /// Opens Folder Structure ▸ Follow Template ▸ on the folder `name`.
    @MainActor
    func openFollowTemplate(of name: String, in app: XCUIApplication) {
        row(name, in: app).press(forDuration: 1)
        let structure = app.buttons["Folder Structure"].firstMatch
        XCTAssertTrue(structure.waitForExistence(timeout: 10), "the folder's menu")
        structure.tap()
        let follow = app.buttons["Follow Template"].firstMatch
        XCTAssertTrue(follow.waitForExistence(timeout: 10))
        follow.tap()
        XCTAssertTrue(app.buttons["Household Year…"].firstMatch.waitForExistence(timeout: 10))
    }

    /// Stop Following on the folder `name`, which follows Household Year.
    @MainActor
    func stopFollowing(_ name: String, in app: XCUIApplication) {
        openFollowTemplate(of: name, in: app)
        app.buttons["Stop Following “Household Year”"].firstMatch.tap()
        XCTAssertTrue(app.eventually { (self.row(name, in: app).value as? String ?? "").isEmpty })
    }

    /// Makes the folder of the year after `year` with the same folders, from the bar, and
    /// gives its name; the folder that holds both shows again.
    @MainActor
    func makeNextYear(after year: String, in app: XCUIApplication) throws -> String {
        let next = try String(XCTUnwrap(Int(year)) + 1)
        addFolder(next, in: app)
        row(next, in: app).tap()
        let offer = app.buttons["Create Folders…"].firstMatch
        XCTAssertTrue(offer.waitForExistence(timeout: 10))
        offer.tap()
        let create = app.buttons["Create Folders"].firstMatch
        XCTAssertTrue(create.waitForExistence(timeout: 10))
        create.tap()
        XCTAssertTrue(row("Receipts", in: app).waitForExistence(timeout: 10))
        let up = app.buttons["Enclosing Folder"].firstMatch
        (up.exists ? up : app.buttons["enclosingFolder"].firstMatch).tap()
        XCTAssertTrue(row(year, in: app).waitForExistence(timeout: 10))
        return next
    }
}
