import AppKit
import XCTest

/// The scenes of the demo videos (ADR 0158): each test plays a scene on the sandbox
/// volumes under a scheme that keeps XCTest's screen recording, and attaches when the test
/// and the scene started and ended and where its window was, so `tools/build.sh
/// demovideos` can cut the scene out. The scenes use visible controls, as a shortcut does
/// not show on video. `ci` and `apptest` skip this class.
final class DemoVideoTests: XCTestCase {
    private static let timeout: TimeInterval = 10
    /// The size of the window's content, as on the screenshots (ADR 0041).
    private static let windowSize = "1280x800"
    /// The stillness at a scene's start and end, wider than the recording's few tenths of
    /// a second of delay after the test starts.
    private static let still: TimeInterval = 1.5
    /// The pause after each step, long enough to see what it did.
    private static let beat: TimeInterval = 0.5
    /// How long a drag holds the item before it moves.
    private static let dragPress: TimeInterval = 0.3
    /// How long a drag holds over its target before it drops, so the badge shows.
    private static let dragHold: TimeInterval = 0.8

    /// When the test, and with it XCTest's screen recording, started.
    private var testStart: TimeInterval = 0

    override func setUpWithError() throws {
        testStart = Date().timeIntervalSince1970
    }

    @MainActor func testExplorerLight() throws { try explorer(dark: false) }
    @MainActor func testExplorerDark() throws { try explorer(dark: true) }

    // MARK: - Scenes

    /// What Treewise does as Explorer does: into a folder and the tree follows, an invoice
    /// cut and pasted into another folder from the command bar, then the window split and
    /// the invoice dragged to the other disk, which copies it.
    @MainActor
    private func explorer(dark: Bool) throws {
        let app = try launch(dark: dark)
        let window = app.windows.firstMatch
        let list = window.tables.firstMatch
        let scene = try begin("explorer", dark: dark, window: window)

        open("Documents", in: list)
        open("Invoices", in: list)
        cutAndPaste("Invoice 2026-09.pdf", to: "Administration", in: window)
        split(window, in: app)
        dragToOtherDisk("Invoice 2026-09.pdf", in: window)
        end(scene)
    }

    // MARK: - Steps

    /// Cuts a file of the list with the command bar, goes to a folder in the tree and
    /// pastes it there, and selects it.
    @MainActor
    private func cutAndPaste(_ file: String, to folder: String, in window: XCUIElement) {
        let list = window.tables.firstMatch
        let item = list.staticTexts[file]
        XCTAssertTrue(item.waitForExistence(timeout: Self.timeout))
        item.click()
        pause()
        window.buttons["Cut"].firstMatch.click()
        pause()
        let target = window.outlines.staticTexts[folder]
        XCTAssertTrue(target.waitForExistence(timeout: Self.timeout), "the tree shows \(folder)")
        target.click()
        XCTAssertTrue(
            XCUIApplication().windows(titled: folder).firstMatch.waitForExistence(
                timeout: Self.timeout), "the window shows \(folder)")
        pause()
        window.buttons["Paste"].firstMatch.click()
        let pasted = list.staticTexts[file]
        XCTAssertTrue(pasted.waitForExistence(timeout: Self.timeout), "the file moved")
        pasted.click()
        pause()
    }

    /// Shows the other disk in the right half and drags a file of the left half there,
    /// holding over the target so the copy badge shows.
    @MainActor
    private func dragToOtherDisk(_ file: String, in window: XCUIElement) {
        let left = window.tables.element(boundBy: 0)
        let right = window.tables.element(boundBy: 1)
        let volume = window.outlines.staticTexts["T7"]
        XCTAssertTrue(volume.waitForExistence(timeout: Self.timeout))
        volume.click()
        XCTAssertTrue(
            right.staticTexts["Footage"].waitForExistence(timeout: Self.timeout),
            "the right half shows T7")
        pause()
        let centre = CGVector(dx: 0.5, dy: 0.5)
        let below = CGVector(dx: 0.5, dy: 0.75)
        left.staticTexts[file].coordinate(withNormalizedOffset: centre).click(
            forDuration: Self.dragPress, thenDragTo: right.coordinate(withNormalizedOffset: below),
            withVelocity: .default, thenHoldForDuration: Self.dragHold)
        XCTAssertTrue(
            right.staticTexts[file].waitForExistence(timeout: Self.timeout),
            "the drag to the other disk copied the file")
    }

    /// Opens a folder of the list with a double click and waits for the window to show it.
    @MainActor
    private func open(_ folder: String, in list: XCUIElement) {
        let row = list.staticTexts[folder]
        XCTAssertTrue(row.waitForExistence(timeout: Self.timeout), folder)
        row.doubleClick()
        XCTAssertTrue(
            XCUIApplication().windows(titled: folder).firstMatch.waitForExistence(
                timeout: Self.timeout), "the window shows \(folder)")
        pause()
    }

    /// Splits the window with the command bar's Split View button, an on and off button.
    @MainActor
    private func split(_ window: XCUIElement, in app: XCUIApplication) {
        let button = window.checkBoxes["Split View"]
        XCTAssertTrue(button.waitForExistence(timeout: Self.timeout), "the Split View button")
        button.click()
        XCTAssertTrue(app.eventually { window.tables.count == 2 }, "two halves")
        pause()
    }

    // MARK: - Helpers

    /// A scene being recorded: its name and when it started.
    private struct Scene {
        let name: String
        let start: TimeInterval
        let frame: CGRect
    }

    /// Lets the window settle and notes the scene's start and the window's frame.
    @MainActor
    private func begin(_ name: String, dark: Bool, window: XCUIElement) throws -> Scene {
        rest(Self.still)
        return Scene(
            name: name + (dark ? "-dark" : "-light"), start: Date().timeIntervalSince1970,
            frame: window.frame)
    }

    /// Ends a scene with a still moment and attaches its times and frame for the cut.
    @MainActor
    private func end(_ scene: Scene) {
        rest(Self.still)
        let mark: [String: Any] = [
            "scene": scene.name, "testStart": testStart, "start": scene.start,
            "end": Date().timeIntervalSince1970,
            "frame": [
                scene.frame.minX, scene.frame.minY, scene.frame.width, scene.frame.height,
            ],
            "screenWidth": NSScreen.screens.first?.frame.width ?? 0,
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: mark) else {
            XCTFail("the scene's mark")
            return
        }
        let attachment = XCTAttachment(data: data, uniformTypeIdentifier: "public.json")
        attachment.name = "demovideo-" + scene.name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func pause() { rest(Self.beat) }

    /// Waits a fixed time: a video's rhythm, not a condition to wait for.
    private func rest(_ duration: TimeInterval) {
        _ = XCTWaiter.wait(for: [XCTestExpectation(description: "rest")], timeout: duration)
    }

    /// Starts Treewise on the sandbox volumes with the default settings, in English.
    @MainActor
    private func launch(dark: Bool) throws -> XCUIApplication {
        guard let sandbox = ProcessInfo.processInfo.environment["TREEWISE_SANDBOX"] else {
            throw XCTSkip("Run with tools/build.sh demovideos, which attaches the sandbox.")
        }
        let app = XCUIApplication()
        app.launchArguments = [
            "-TreewiseSandbox", sandbox, "-TreewiseFreshSettings", "YES",
            "-TreewiseWindowSize", Self.windowSize, "-ApplePersistenceIgnoreState", "YES",
            "-TreewiseAppearance", dark ? "dark" : "light",
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
        ]
        app.launch()
        XCTAssertTrue(app.tables.firstMatch.waitForExistence(timeout: Self.timeout))
        return app
    }
}
