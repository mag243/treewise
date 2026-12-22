import AppKit
import XCTest

/// The screenshots of the download page (ADR 0041): each test sets up a scene
/// on the sandbox volumes and keeps a screenshot of it. Run with
/// `tools/build.sh screenshots`, which passes the volumes in
/// `TREEWISE_SANDBOX`; `ci` skips this class.
final class ScreenshotTests: XCTestCase {
    private static let timeout: TimeInterval = 10
    /// The size of a window's content in every screenshot.
    private static let windowSize = "1280x800"
    /// How long a scene settles before its screenshot: thumbnails and the
    /// details pane's preview load in the background and offer nothing to
    /// wait for. A screenshot tests no behaviour, so a fixed pause is fine.
    private static let settle: TimeInterval = 2
    /// A point in the list below its rows, empty in every scene's folder.
    private static let emptyPartOfList = CGVector(dx: 0.5, dy: 0.8)

    // Each scene in light and in dark, to choose from for the page.

    @MainActor func testMainWindowLight() throws { try mainWindow(dark: false) }
    @MainActor func testMainWindowDark() throws { try mainWindow(dark: true) }
    @MainActor func testIconViewLight() throws { try iconView(dark: false) }
    @MainActor func testIconViewDark() throws { try iconView(dark: true) }
    @MainActor func testTabsLight() throws { try tabs(dark: false) }
    @MainActor func testTabsDark() throws { try tabs(dark: true) }
    @MainActor func testTwoWindowsBesideLight() throws { try twoWindowsBeside(dark: false) }
    @MainActor func testTwoWindowsBesideDark() throws { try twoWindowsBeside(dark: true) }
    @MainActor func testNameSuggestionsLight() throws { try nameSuggestions(dark: false) }
    @MainActor func testNameSuggestionsDark() throws { try nameSuggestions(dark: true) }
    @MainActor func testCopyToAnotherVolumeLight() throws { try copyToAnotherVolume(dark: false) }
    @MainActor func testCopyToAnotherVolumeDark() throws { try copyToAnotherVolume(dark: true) }
    @MainActor func testFolderTemplateLight() throws { try folderTemplate(dark: false) }
    @MainActor func testFolderTemplateDark() throws { try folderTemplate(dark: true) }
    @MainActor func testGitStatusLight() throws { try gitStatus(dark: false) }
    @MainActor func testGitStatusDark() throws { try gitStatus(dark: true) }
    @MainActor func testSplitViewLight() throws { try splitView(dark: false) }
    @MainActor func testSplitViewDark() throws { try splitView(dark: true) }

    // MARK: - Scenes

    @MainActor
    private func iconView(dark: Bool) throws {
        let app = try launch(dark: dark)
        go(to: "Downloads", in: app)
        app.typeKey("1", modifierFlags: .command)
        XCTAssertTrue(
            app.collectionViews.staticTexts["Floor plan.pdf"].waitForExistence(
                timeout: Self.timeout))
        settleScene()
        keep(app.windows.firstMatch.screenshot(), as: name("02-icons", dark: dark))
    }

    @MainActor
    private func tabs(dark: Bool) throws {
        let app = try launch(dark: dark)
        go(to: "Projects", in: app)
        app.typeKey("t", modifierFlags: .command)
        go(to: "../Pictures", in: app)
        app.typeKey("t", modifierFlags: .command)
        go(to: "../Documents", in: app)
        XCTAssertTrue(
            app.tables.staticTexts["Budget 2026.xlsx"].waitForExistence(timeout: Self.timeout))
        settleScene()
        keep(app.windows.firstMatch.screenshot(), as: name("03-tabs", dark: dark))
    }

    @MainActor
    private func twoWindowsBeside(dark: Bool) throws {
        let app = try launch(dark: dark)
        go(to: "Documents", in: app)
        app.typeKey("n", modifierFlags: [.command, .option])
        XCTAssertTrue(app.windows.element(boundBy: 1).waitForExistence(timeout: Self.timeout))
        go(to: "../Projects", in: app)
        let first = app.windows.element(boundBy: 0)
        let second = app.windows.element(boundBy: 1)
        XCTAssertTrue(app.eventually { first.frame.intersection(second.frame).width <= 0 })
        // Only the screen beneath both windows, so the desktop and other apps
        // stay out; the windows are on the main display.
        settleScene()
        keep(
            try crop(XCUIScreen.main.screenshot(), to: first.frame.union(second.frame)),
            as: name("04-beside", dark: dark))
    }

    /// The overview of a folder's names, with the pattern the free add-on recognized in its
    /// header, the files to rename and, opened below them, the files that already fit.
    @MainActor
    private func nameSuggestions(dark: Bool) throws {
        let app = try launch(dark: dark)
        go(to: "Documents/Taxes", in: app)
        XCTAssertTrue(
            app.tables.staticTexts["Payment reminder.pdf"].waitForExistence(timeout: Self.timeout))
        // Nothing selected, so the whole folder is reviewed.
        let file = app.menuBarItems["File"]
        file.click()
        file.menuItems["Suggest Names…"].click()
        let review = app.windows.matching(NSPredicate(format: "title BEGINSWITH 'Suggest Names'"))
            .firstMatch
        XCTAssertTrue(review.waitForExistence(timeout: Self.timeout))
        XCTAssertTrue(
            review.outlines.staticTexts["Payment reminder.pdf"].waitForExistence(
                timeout: Self.timeout))
        let header = review.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Add-ons:'"))
            .firstMatch
        if header.waitForExistence(timeout: Self.timeout) { header.click() }
        // The list gets the whole width, so the proposed names show in full.
        let hidePreview = review.buttons["Hide Preview"]
        if hidePreview.exists { hidePreview.click() }
        let alreadyFit = review.buttons.matching(
            NSPredicate(format: "label ENDSWITH 'files already fit'")
        ).firstMatch
        XCTAssertTrue(alreadyFit.waitForExistence(timeout: Self.timeout), "the files that fit")
        alreadyFit.click()
        settleScene()
        keep(review.screenshot(), as: name("05-names", dark: dark))
    }

    /// A folder of clips copied to the other volume, and the progress of its copy.
    @MainActor
    private func copyToAnotherVolume(dark: Bool) throws {
        let app = try launch(dark: dark)
        go(to: "Movies", in: app)
        let window = app.windows.firstMatch
        let folder = window.tables.staticTexts["Raw footage"]
        XCTAssertTrue(folder.waitForExistence(timeout: Self.timeout))
        folder.click()
        app.typeKey("c", modifierFlags: .command)
        let volume = window.outlines.staticTexts["T7"]
        XCTAssertTrue(volume.waitForExistence(timeout: Self.timeout))
        volume.click()
        XCTAssertTrue(
            window.tables.staticTexts["Footage"].waitForExistence(timeout: Self.timeout),
            "the volume shows")
        // Paste goes to the folder that has the focus, so the list takes it from the sidebar.
        window.tables.firstMatch.coordinate(withNormalizedOffset: Self.emptyPartOfList).click()
        app.typeKey("v", modifierFlags: .command)
        let stop = window.buttons["Stop"]
        XCTAssertTrue(stop.waitForExistence(timeout: Self.timeout), "the copy shows its progress")
        keep(window.screenshot(), as: name("06-progress", dark: dark))
        stop.click()
    }

    /// A year's folders about to be saved as a template: the sheet with the tree of folders.
    @MainActor
    private func folderTemplate(dark: Bool) throws {
        let app = try launch(dark: dark)
        go(to: "Documents/Administration", in: app)
        let window = app.windows.firstMatch
        let year = window.tables.staticTexts["2025"]
        XCTAssertTrue(year.waitForExistence(timeout: Self.timeout))
        year.rightClick()
        window.tables.menus.submenuItem("Save as Template…", in: "Folder Structure").click()
        let sheet = window.sheets.firstMatch
        XCTAssertTrue(
            sheet.staticTexts["Appeals"].waitForExistence(timeout: Self.timeout),
            "the sheet shows the tree")
        settleScene()
        keep(window.screenshot(), as: name("07-templates", dark: dark))
        sheet.buttons["Cancel"].click()
    }

    /// The sandbox's repository: an item in each git state with its badge, the Git column
    /// shown, the branch in the status bar and the repository marked in the sidebar.
    @MainActor
    private func gitStatus(dark: Bool) throws {
        let app = try launch(dark: dark)
        go(to: "Projects/Treewise", in: app)
        let window = app.windows.firstMatch
        let table = window.tables.firstMatch
        XCTAssertTrue(
            table.images["Git: conflict"].waitForExistence(timeout: Self.timeout),
            "the folder in conflict shows its badge")
        table.buttons["Size"].rightClick()
        let column = app.menuItems["Git"]
        XCTAssertTrue(column.waitForExistence(timeout: Self.timeout), "the headers' menu")
        column.click()
        XCTAssertTrue(table.buttons["Git"].waitForExistence(timeout: Self.timeout), "the column")
        XCTAssertTrue(
            window.staticTexts["gitBranch"].waitForExistence(timeout: Self.timeout),
            "the branch")
        settleScene()
        keep(window.screenshot(), as: name("08-git", dark: dark))
    }

    /// One window split in two (ADR 0154): Documents as a list on the left and, in the
    /// active right half, Pictures as icons.
    @MainActor
    private func splitView(dark: Bool) throws {
        let app = try launch(dark: dark)
        go(to: "Documents", in: app)
        let window = app.windows.firstMatch
        app.typeKey("\\", modifierFlags: [.command, .control])
        XCTAssertTrue(app.eventually { window.tables.count == 2 }, "two halves")
        app.go(to: "../Pictures", timeout: Self.timeout, title: "Documents | Pictures")
        app.typeKey("1", modifierFlags: .command)
        XCTAssertTrue(
            window.collectionViews.staticTexts["Wallpaper.jpg"].waitForExistence(
                timeout: Self.timeout), "the right half shows Pictures as icons")
        settleScene()
        keep(window.screenshot(), as: name("09-split", dark: dark))
    }

    @MainActor
    private func mainWindow(dark: Bool) throws {
        let app = try launch(dark: dark)
        go(to: "Pictures", in: app)
        // A picture, so the details pane shows its preview.
        let picture = app.tables.staticTexts["Wallpaper.jpg"]
        XCTAssertTrue(picture.waitForExistence(timeout: Self.timeout))
        picture.click()
        app.typeKey("p", modifierFlags: [.command, .shift])
        settleScene()
        keep(app.windows.firstMatch.screenshot(), as: name("01-main", dark: dark))
    }

    // MARK: - Helpers

    /// A screenshot's name: the scene and its appearance, as 01-main-dark.
    private func name(_ scene: String, dark: Bool) -> String {
        scene + (dark ? "-dark" : "-light")
    }

    /// Starts Treewise on the sandbox volumes with the default settings.
    @MainActor
    private func launch(dark: Bool) throws -> XCUIApplication {
        guard let sandbox = ProcessInfo.processInfo.environment["TREEWISE_SANDBOX"] else {
            throw XCTSkip("Run with tools/build.sh screenshots, which attaches the sandbox.")
        }
        let app = XCUIApplication()
        app.launchArguments = [
            "-TreewiseSandbox", sandbox, "-TreewiseFreshSettings", "YES",
            "-TreewiseWindowSize", Self.windowSize, "-ApplePersistenceIgnoreState", "YES",
            "-TreewiseAppearance", dark ? "dark" : "light",
            // The download page is in English.
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
        ]
        app.launch()
        XCTAssertTrue(app.tables.firstMatch.waitForExistence(timeout: Self.timeout))
        return app
    }

    @MainActor
    private func go(to path: String, in app: XCUIApplication) {
        app.go(to: path, timeout: Self.timeout)
    }

    /// Lets the scene settle, so thumbnails and previews are in it.
    private func settleScene() {
        _ = XCTWaiter.wait(for: [XCTestExpectation(description: "settle")], timeout: Self.settle)
    }

    @MainActor
    private func keep(_ screenshot: XCUIScreenshot, as name: String) {
        keep(screenshot.image, as: name)
    }

    private func keep(_ image: NSImage, as name: String) {
        let attachment = XCTAttachment(image: image)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// The part of a screenshot of the main display under `rect`, in points
    /// from its top left, as XCUITest gives frames.
    @MainActor
    private func crop(_ screenshot: XCUIScreenshot, to rect: CGRect) throws -> NSImage {
        let full = screenshot.image
        let image = try XCTUnwrap(full.cgImage(forProposedRect: nil, context: nil, hints: nil))
        let main = try XCTUnwrap(NSScreen.screens.first).frame
        XCTAssertTrue(main.width >= rect.maxX, "the windows are on the main display")
        let scale = CGFloat(image.width) / main.width
        let pixels = CGRect(
            x: rect.minX * scale, y: rect.minY * scale, width: rect.width * scale,
            height: rect.height * scale)
        let cropped = try XCTUnwrap(image.cropping(to: pixels.integral))
        return NSImage(cgImage: cropped, size: rect.size)
    }
}
