import AppKit
import XCTest

/// What another app asks Treewise to show opens in Treewise: a folder itself, a file
/// selected in its folder (ADR 0177). The tests ask as another app does, by opening a URL
/// with the app under test; none of them makes Treewise the Mac's file viewer. macOS lets
/// the sandboxed test runner send only what the app declares, which is folders, so a file
/// is given at launch with AppKit's `-NSOpen`, which reaches the app the same way.
extension LaunchTests {
    /// Asks the app under test to open `urls`, as Show in Finder in another app does while
    /// Treewise is the Mac's file viewer. The app is named by where it was built, beside
    /// the test runner, so another copy of Treewise on this Mac is never asked.
    @MainActor
    private func askToShow(_ urls: [URL]) {
        let built = Bundle.main.bundleURL.deletingLastPathComponent()
            .appendingPathComponent("Treewise.app")
        let asked = expectation(description: "the app was asked")
        NSWorkspace.shared.open(
            urls, withApplicationAt: built, configuration: NSWorkspace.OpenConfiguration()
        ) { _, error in
            XCTAssertNil(error)
            asked.fulfill()
        }
        wait(for: [asked], timeout: Self.launchTimeout)
    }

    /// Opens Settings at Other Apps, where what comes from other apps is set.
    @MainActor
    private func openOtherApps(in app: XCUIApplication) -> XCUIElement {
        app.typeKey(",", modifierFlags: .command)
        let settings = app.windows[Self.settingsWindow]
        let tab = settings.toolbars.buttons["Other Apps"]
        XCTAssertTrue(tab.appeared(timeout: Self.launchTimeout), "Settings has an Other Apps tab")
        tab.click()
        return settings
    }

    @MainActor
    private func selectedRows(in app: XCUIApplication) -> XCUIElementQuery {
        app.windows.firstMatch.tables.firstMatch.tableRows.matching(
            NSPredicate(format: "isSelected == true"))
    }

    @MainActor
    func testAFolderAskedForFromOutsideOpensInANewTab() throws {
        let app = try launchApp()
        XCTAssertTrue(app.tables.staticTexts["Notes.md"].appeared(timeout: Self.launchTimeout))

        askToShow([try XCTUnwrap(root).appendingPathComponent("Projects")])

        XCTAssertTrue(app.waitForSecondTab(), "the folder opens as a tab of the window in front")
        XCTAssertTrue(
            app.windows(titled: "Projects").firstMatch.appeared(timeout: Self.launchTimeout),
            "the new tab shows the folder itself")
    }

    @MainActor
    func testAFileGivenAtLaunchIsSelectedInItsFolder() throws {
        let documents = try XCTUnwrap(root).appendingPathComponent("Documents")
        for name in ["Letter.txt", "Report.txt", "Summary.txt"] {
            try Data(name.utf8).write(to: documents.appendingPathComponent(name))
        }

        let app = try launchApp(["-NSOpen", documents.appendingPathComponent("Report.txt").path])

        XCTAssertTrue(
            app.windows(titled: "Documents").firstMatch.appeared(timeout: Self.launchTimeout),
            "the file's folder opens")
        let selected = selectedRows(in: app)
        XCTAssertTrue(
            app.eventually {
                selected.count == 1 && selected.firstMatch.staticTexts["Report.txt"].exists
            }, "the file is selected, and nothing else")
        XCTAssertEqual(app.windows.count, 1, "no window opens at the start folder beside it")
    }

    @MainActor
    func testAFolderAlreadyShownComesToTheFrontWithoutANewTab() throws {
        let app = try launchApp()
        XCTAssertTrue(app.tables.staticTexts["Notes.md"].appeared(timeout: Self.launchTimeout))
        let root = try XCTUnwrap(root)

        askToShow([root.appendingPathComponent("Projects")])
        XCTAssertTrue(app.waitForSecondTab(), "the folder opens as a tab")
        askToShow([root])

        XCTAssertTrue(
            app.windows(titled: try rootName).firstMatch.appeared(timeout: Self.launchTimeout),
            "the tab that shows the folder already comes to the front")
        XCTAssertEqual(app.tabGroups.firstMatch.tabs.count, 2, "no third tab opens")
    }

    @MainActor
    func testAFolderFromOutsideOpensInANewWindowWhenSettingsSaySo() throws {
        let app = try launchApp()
        XCTAssertTrue(app.tables.staticTexts["Notes.md"].appeared(timeout: Self.launchTimeout))
        let settings = openOtherApps(in: app)
        let placement = settings.popUpButtons["Folders from other apps open in"]
        XCTAssertTrue(placement.appeared(timeout: Self.launchTimeout))
        XCTAssertEqual(placement.value as? String, "A new tab", "a new tab unless chosen")
        placement.click()
        placement.menuItems["A new window"].click()
        settings.typeKey("w", modifierFlags: .command)

        askToShow([try XCTUnwrap(root).appendingPathComponent("Projects")])

        XCTAssertTrue(
            app.windows(titled: "Projects").firstMatch.appeared(timeout: Self.launchTimeout),
            "the folder opens")
        XCTAssertEqual(
            app.windows(titled: try rootName).count, 1,
            "the first window is still there, as a window of its own")
        XCTAssertFalse(
            app.tabGroups.firstMatch.exists && app.tabGroups.firstMatch.tabs.count >= 2,
            "no tab was added")
    }

    @MainActor
    func testAFolderGivenAtLaunchOpensWithoutAWindowAtTheStartFolder() throws {
        let projects = try XCTUnwrap(root).appendingPathComponent("Projects")
        try Data("plan".utf8).write(to: projects.appendingPathComponent("Plan.txt"))

        let app = try launchApp(["-NSOpen", projects.path])

        XCTAssertTrue(
            app.tables.staticTexts["Plan.txt"].appeared(timeout: Self.launchTimeout),
            "the window shows the folder asked for")
        XCTAssertEqual(app.windows.count, 1, "no window opens at the start folder beside it")
    }

    @MainActor
    func testTheSwitchForShowingFilesInsteadOfFinderTurnsOnItsOption() throws {
        let app = try launchApp()
        XCTAssertTrue(app.tables.staticTexts["Notes.md"].appeared(timeout: Self.launchTimeout))
        let settings = openOtherApps(in: app)
        let replaces = settings.checkBoxes["Show files in Treewise instead of Finder"]
        let again = settings.checkBoxes["Turn on again when macOS turns it off"]
        XCTAssertTrue(replaces.appeared(timeout: Self.launchTimeout))
        XCTAssertEqual(replaces.value as? Int, 0, "off until the user turns it on")
        XCTAssertFalse(again.isEnabled, "the option is for a switch that is on")

        replaces.click()

        XCTAssertTrue(app.eventually { replaces.value as? Int == 1 && again.isEnabled })
        replaces.click()
        XCTAssertTrue(app.eventually { replaces.value as? Int == 0 && !again.isEnabled })
    }

    @MainActor
    func testAsksAtLaunchWhenTheSettingWasTurnedOffOutsideTreewise() throws {
        let app = try launchApp(["-TreewiseFileViewerNames", "none"])
        let question = app.dialogs.firstMatch
        XCTAssertTrue(
            question.buttons["Turn On Again"].appeared(timeout: Self.launchTimeout),
            "Treewise asks, as the setting it was chosen for is gone")
        XCTAssertTrue(
            question.checkBoxes["Turn on again automatically from now on"].exists)

        question.buttons["Leave Off"].click()

        XCTAssertTrue(app.tables.staticTexts["Notes.md"].appeared(timeout: Self.launchTimeout))
        let replaces = openOtherApps(in: app)
            .checkBoxes["Show files in Treewise instead of Finder"]
        XCTAssertTrue(replaces.appeared(timeout: Self.launchTimeout))
        XCTAssertEqual(replaces.value as? Int, 0, "Leave Off turns the switch off")
    }

    @MainActor
    func testTurnOnAgainAtLaunchKeepsTheSwitchOnAndTheChoiceToDoSoUnasked() throws {
        let app = try launchApp(["-TreewiseFileViewerNames", "none"])
        let question = app.dialogs.firstMatch
        XCTAssertTrue(question.buttons["Turn On Again"].appeared(timeout: Self.launchTimeout))
        question.checkBoxes["Turn on again automatically from now on"].click()

        question.buttons["Turn On Again"].click()

        XCTAssertTrue(app.tables.staticTexts["Notes.md"].appeared(timeout: Self.launchTimeout))
        let settings = openOtherApps(in: app)
        let replaces = settings.checkBoxes["Show files in Treewise instead of Finder"]
        XCTAssertTrue(replaces.appeared(timeout: Self.launchTimeout))
        XCTAssertEqual(replaces.value as? Int, 1, "the switch stays on")
        XCTAssertEqual(
            settings.checkBoxes["Turn on again when macOS turns it off"].value as? Int, 1,
            "the checkbox of the question is the option in Settings")
    }

    @MainActor
    func testAsksAtLaunchNamingTheAppThatTookOver() throws {
        let app = try launchApp(["-TreewiseFileViewerNames", "com.example.other-viewer"])
        let question = app.dialogs.firstMatch
        XCTAssertTrue(question.buttons["Turn On Again"].appeared(timeout: Self.launchTimeout))
        XCTAssertTrue(
            question.staticTexts.matching(
                NSPredicate(format: "value CONTAINS %@", "com.example.other-viewer")
            ).firstMatch.exists, "the question names the app")
        XCTAssertFalse(
            question.checkBoxes.firstMatch.exists,
            "another app's choice is never undone unasked, so there is no checkbox")
        question.buttons["Leave Off"].click()
    }
}
