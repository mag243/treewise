import XCTest

/// The address bar's separators: each opens a menu of the folders inside the
/// folder before it.
extension LaunchTests {
    @MainActor
    func testASeparatorsMenuGoesToAFolderBeside() throws {
        let app = try launchApp()
        let rootName = try rootName
        XCTAssertTrue(
            app.tables.staticTexts["Projects"].appeared(timeout: Self.launchTimeout))
        app.tables.staticTexts["Projects"].doubleClick()
        XCTAssertTrue(
            app.windows(titled: "Projects").firstMatch.appeared(
                timeout: Self.launchTimeout))
        let separator = app.buttons["Folders in \(rootName)"]
        XCTAssertTrue(separator.appeared(timeout: Self.launchTimeout))
        separator.click()
        // The menu bar has a Documents item too; the separator's menu is the
        // one on screen.
        var documents: XCUIElement?
        XCTAssertTrue(
            app.eventually {
                documents = app.menuItems.matching(identifier: "Documents")
                    .allElementsBoundByIndex.first(where: \.isHittable)
                return documents != nil
            }, "the menu lists the folders beside Projects")
        try XCTUnwrap(documents).click()
        XCTAssertTrue(
            app.windows(titled: "Documents").firstMatch.appeared(
                timeout: Self.launchTimeout),
            "choosing one goes there")
    }
}

/// A path that does not fit puts its first folders behind `«` (ADR 0069).
extension LaunchTests {
    @MainActor
    func testANarrowWindowPutsTheFirstFoldersBehindAMenu() throws {
        let deep = ["Quarterly reports of the company", "Second half of the year", "Deepest"]
        let root = try XCTUnwrap(root)
        try FileManager.default.createDirectory(
            at: deep.reduce(root.appendingPathComponent("Projects")) {
                $0.appendingPathComponent($1)
            },
            withIntermediateDirectories: true)
        let app = XCUIApplication()
        app.launchArguments =
            [
                "-TreewiseRoot", root.path, "-ApplePersistenceIgnoreState", "YES",
                "-TreewiseWindowSize", "640x420",
            ] + OpenedLog.arguments(for: root)
        app.launch()
        for name in ["Projects"] + deep {
            let row = app.tables.staticTexts[name]
            XCTAssertTrue(row.appeared(timeout: Self.launchTimeout), "\(name) shows")
            row.doubleClick()
            XCTAssertTrue(
                app.windows(titled: name).firstMatch.appeared(timeout: Self.launchTimeout))
        }

        let above = app.menuButtons["Folders Above"]
        XCTAssertTrue(above.appeared(timeout: Self.launchTimeout), "« shows")
        XCTAssertEqual(above.title, "", "« stands alone")
        XCTAssertTrue(app.buttons["Deepest"].isHittable, "the folder shown keeps its place")
        above.click()
        let rootItem = app.menuItems[root.lastPathComponent]
        XCTAssertTrue(rootItem.appeared(timeout: Self.launchTimeout), "« lists the start")
        rootItem.click()
        XCTAssertTrue(
            app.windows(titled: root.lastPathComponent).firstMatch.appeared(
                timeout: Self.launchTimeout),
            "choosing a folder there goes to it")
    }
}

/// A path being typed survives Treewise going to the background and back, as
/// another app's window comes forward for a moment.
extension LaunchTests {
    @MainActor
    func testAPathBeingTypedSurvivesAnotherAppComingForward() throws {
        let app = try launchApp()
        XCTAssertTrue(
            app.tables.staticTexts["Notes.md"].appeared(timeout: Self.launchTimeout))
        app.typeKey("l", modifierFlags: .command)
        let field = app.textFields["Address"]
        XCTAssertTrue(field.appeared(timeout: Self.launchTimeout), "⌘L shows the field")
        app.typeKey("a", modifierFlags: .command)
        let path = try XCTUnwrap(root).appendingPathComponent("Projects").path + "/"
        let half = path.index(path.startIndex, offsetBy: path.count / 2)
        app.typeText(String(path[..<half]))
        XCUIApplication(bundleIdentifier: "com.apple.finder").activate()
        app.activate()
        app.typeText(String(path[half...]))
        app.typeKey(.return, modifierFlags: [])
        XCTAssertTrue(
            app.windows(titled: "Projects").firstMatch.appeared(timeout: Self.launchTimeout),
            "the typing goes on in the field, and Return goes there")
    }
}

/// The path sits in the middle of the address bar, its folders and separators on one line.
extension LaunchTests {
    /// How far apart two middles may be and still look level.
    private static let levelTolerance: CGFloat = 1

    @MainActor
    func testThePathSitsInTheMiddleOfTheAddressBar() throws {
        let app = try launchApp()
        let rootName = try rootName
        XCTAssertTrue(
            app.tables.staticTexts["Projects"].appeared(timeout: Self.launchTimeout))
        app.tables.staticTexts["Projects"].doubleClick()
        let window = app.windows(titled: "Projects").firstMatch
        XCTAssertTrue(window.appeared(timeout: Self.launchTimeout))
        let bar = window.buttons["Type a path"]
        let folder = window.buttons["Projects"]
        let separator = window.buttons["Folders in \(rootName)"]
        XCTAssertTrue(separator.appeared(timeout: Self.launchTimeout))
        let middle = bar.frame.midY
        for (name, element) in [("folder", folder), ("separator", separator)] {
            XCTAssertEqual(
                element.frame.midY, middle, accuracy: Self.levelTolerance,
                "the \(name) sits in the middle of the bar: \(element.frame) in \(bar.frame)")
        }
    }
}

/// The address bar finds what Go to Folder finds, with the list below it (ADR 0208).
extension LaunchTests {
    /// Starts the app on Projects with the folders Sources and Tests in it, and opens the field.
    @MainActor
    private func launchTypingInProjects() throws -> (XCUIApplication, XCUIElement) {
        let root = try XCTUnwrap(root)
        for name in ["Sources", "Tests"] {
            try FileManager.default.createDirectory(
                at: root.appendingPathComponent("Projects/\(name)/Inner"),
                withIntermediateDirectories: true)
        }
        let app = try launchApp()
        let projects = app.tables.staticTexts["Projects"]
        XCTAssertTrue(projects.appeared(timeout: Self.launchTimeout))
        projects.doubleClick()
        XCTAssertTrue(
            app.windows(titled: "Projects").firstMatch.appeared(timeout: Self.launchTimeout))
        app.typeKey("l", modifierFlags: .command)
        let field = app.textFields["Address"]
        XCTAssertTrue(field.appeared(timeout: Self.launchTimeout), "⌘L shows the field")
        return (app, field)
    }

    @MainActor
    private func foundRow(_ start: String, in app: XCUIApplication) -> XCUIElement {
        app.windows.firstMatch.buttons.matching(identifier: "goToFolderRow")
            .matching(NSPredicate(format: "label BEGINSWITH %@", start)).firstMatch
    }

    @MainActor
    func testTheAddressBarOpensWithTheFoldersInTheOneShownAndAClickGoesThere() throws {
        let (app, field) = try launchTypingInProjects()
        XCTAssertTrue(
            (field.value as? String)?.hasSuffix("/Projects") == true, "it holds the path")
        XCTAssertTrue(foundRow("Projects", in: app).appeared(timeout: Self.launchTimeout))
        let tests = foundRow("Tests", in: app)
        XCTAssertTrue(tests.appeared(timeout: Self.launchTimeout), "with the folders in it")
        XCTAssertTrue(app.staticTexts["In “Projects”"].exists)
        tests.click()
        XCTAssertTrue(
            app.windows(titled: "Tests").firstMatch.appeared(timeout: Self.launchTimeout),
            "a click goes there: \(app.windows.firstMatch.title), list \(tests.exists)")
        XCTAssertTrue(app.eventually { !field.exists && !tests.exists }, "the list goes too")
    }

    @MainActor
    func testTabFillsInAFolderOfAPathAndReturnGoesThere() throws {
        let (app, field) = try launchTypingInProjects()
        app.typeText("./So")
        XCTAssertTrue(foundRow("Sources", in: app).appeared(timeout: Self.launchTimeout))
        app.typeKey(.tab, modifierFlags: [])
        XCTAssertTrue(
            app.eventually { field.value as? String == "./Sources/" }, "⇥ fills it in")
        app.typeText("In")
        XCTAssertTrue(foundRow("Inner", in: app).appeared(timeout: Self.launchTimeout))
        app.typeKey(.tab, modifierFlags: [])
        app.typeKey(.return, modifierFlags: [])
        XCTAssertTrue(
            app.windows(titled: "Inner").firstMatch.appeared(timeout: Self.launchTimeout))
    }

    @MainActor
    func testAPieceOfANameInTheAddressBarFindsAFolderAndNothingFoundIsSaid() throws {
        let (app, field) = try launchTypingInProjects()
        app.typeText("zzz/")
        XCTAssertTrue(
            app.staticTexts["No folder for “zzz/”"].appeared(timeout: Self.launchTimeout))
        app.typeKey(.return, modifierFlags: [])
        XCTAssertTrue(field.exists, "Return stays in the field")
        app.typeKey("a", modifierFlags: .command)
        app.typeText("ests")
        XCTAssertTrue(foundRow("Tests", in: app).appeared(timeout: Self.launchTimeout))
        app.typeKey(.return, modifierFlags: .command)
        XCTAssertTrue(
            app.windows(titled: "Tests").firstMatch.appeared(timeout: Self.launchTimeout))
        XCTAssertEqual(app.windows.firstMatch.tabs.count, 2, "⌘↩ opens a tab")
    }

    @MainActor
    func testEscapeClosesTheAddressBarsListAndGoesNowhere() throws {
        let (app, field) = try launchTypingInProjects()
        XCTAssertTrue(foundRow("Tests", in: app).appeared(timeout: Self.launchTimeout))
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(app.eventually { !field.exists }, "the bar shows the path again")
        XCTAssertFalse(foundRow("Tests", in: app).exists)
        XCTAssertTrue(app.windows(titled: "Projects").firstMatch.exists)
    }
}
