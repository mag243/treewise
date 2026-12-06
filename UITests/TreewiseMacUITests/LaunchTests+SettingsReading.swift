import XCTest

/// The group Reading on Settings › Add-ons: each row's control stands at the row's end.
extension LaunchTests {
    /// The room between the end of a row's control and the group's edge: the group's
    /// padding and its edge.
    private static let readingRowInset: CGFloat = 13
    /// What two frames may differ by and still be at the same place, as frames are rounded.
    private static let rounding: CGFloat = 1.5

    /// The list of cards is as wide as the group, so its end is the group's.
    @MainActor
    func testTheControlsOfReadingStandAtTheirRowsEnd() throws {
        let app = try launchApp()
        XCTAssertTrue(
            app.tables.staticTexts["Notes.md"].appeared(timeout: Self.launchTimeout))
        app.typeKey(",", modifierFlags: .command)
        let settings = app.windows[Self.settingsWindow]
        let tab = settings.toolbars.buttons["Add-ons"]
        XCTAssertTrue(tab.appeared(timeout: Self.launchTimeout))
        tab.click()
        let yearBefore = settings.switches["Also read names in the same folder a year before"]
        XCTAssertTrue(yearBefore.appeared(timeout: Self.launchTimeout), "Reading has its switch")
        let list = settings.scrollViews.firstMatch
        XCTAssertTrue(list.exists, "the list of cards")
        let end = list.frame.maxX - Self.readingRowInset
        XCTAssertEqual(
            yearBefore.frame.maxX, end, accuracy: Self.rounding,
            "the switch stands at the end of its row")
        let clear = settings.buttons["Clear"]
        guard clear.exists else { return }
        XCTAssertEqual(
            clear.frame.maxX, end, accuracy: Self.rounding, "Clear stands at the end of its row")
    }
}
