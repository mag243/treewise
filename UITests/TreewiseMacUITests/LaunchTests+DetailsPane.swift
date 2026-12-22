import XCTest

/// The details pane sits at the window's right from the top of the folder down, and
/// the list takes the rest of the width.
extension LaunchTests {
    /// How far apart two edges may be and still meet.
    private static let edgeTolerance: CGFloat = 2

    @MainActor
    func testTheDetailsPaneSitsBesideTheListAtTheTop() throws {
        let app = try launchApp()
        let window = app.windows.firstMatch
        let list = window.tables.firstMatch
        XCTAssertTrue(list.staticTexts["Projects"].appeared(timeout: Self.launchTimeout))
        app.typeKey("p", modifierFlags: [.command, .shift])
        let details = window.groups["Details"]
        XCTAssertTrue(details.appeared(timeout: Self.launchTimeout), "the details pane shows")
        let scroll = list.frame
        let pane = details.frame
        XCTAssertEqual(
            pane.maxX, window.frame.maxX, accuracy: Self.edgeTolerance,
            "the pane ends at the window's right: \(pane) in \(window.frame)")
        // The list's header is above the table's rows, so the pane starts no lower than they do.
        XCTAssertLessThanOrEqual(
            pane.minY, scroll.minY + Self.edgeTolerance,
            "the pane starts at the top of the list: \(pane) beside \(scroll)")
        XCTAssertGreaterThanOrEqual(
            scroll.maxX, pane.minX - Self.edgeTolerance,
            "the list reaches the pane: \(scroll) beside \(pane)")
        XCTAssertGreaterThanOrEqual(
            pane.height, scroll.height - Self.edgeTolerance,
            "the pane is as high as the list: \(pane) beside \(scroll)")
    }

    /// A path longer than the pane is high scrolls in it.
    @MainActor
    func testLongDetailsLeaveTheWindowItsHeight() throws {
        let root = try XCTUnwrap(self.root)
        let long = (1...6).map { "A folder with a name of many words, number \($0)" }
        try FileManager.default.createDirectory(
            at: root.appendingPathComponent("Deep/" + long.joined(separator: "/")),
            withIntermediateDirectories: true)
        let app = try launchApp()
        let window = app.windows.firstMatch
        XCTAssertTrue(
            window.tables.staticTexts["Projects"].appeared(timeout: Self.launchTimeout))
        app.typeKey("p", modifierFlags: [.command, .shift])
        XCTAssertTrue(
            window.groups["Details"].appeared(timeout: Self.launchTimeout), "the pane shows")
        let height = window.frame.height
        for folder in ["Deep"] + long {
            let row = window.tables.staticTexts[folder]
            XCTAssertTrue(row.appeared(timeout: Self.launchTimeout), "\(folder) is in the list")
            row.click()
            app.typeKey(.downArrow, modifierFlags: .command)
        }
        app.typeKey(.upArrow, modifierFlags: .command)
        let last = window.tables.staticTexts[long[long.count - 1]]
        XCTAssertTrue(last.appeared(timeout: Self.launchTimeout))
        last.click()
        XCTAssertTrue(
            window.groups["Details"].staticTexts["Where"].appeared(timeout: Self.launchTimeout))
        XCTAssertEqual(
            window.frame.height, height, accuracy: Self.edgeTolerance,
            "the window keeps its height")
        // With scroll bars always shown, the bar stands beside the details, not on them.
        let details = window.groups["Details"]
        let bar = details.scrollBars.firstMatch
        if bar.exists, bar.frame.width > 0 {
            let title = details.staticTexts[long[long.count - 1]].frame
            XCTAssertLessThanOrEqual(
                title.maxX, bar.frame.minX, "the bar \(bar.frame) leaves \(title) free")
        }
    }
}
