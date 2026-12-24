import XCTest

/// Sheets that can be made larger (ADR 0204).
extension UIReviewTests {
    /// How much wider the walk makes a sheet, less than its window has beside it.
    private static let wider: CGFloat = 24
    private static let hold: TimeInterval = 0.2

    /// Makes the report and Edit Folders larger, for the first folder learned from.
    @MainActor
    func resizeSmartFilingSheets(in window: XCUIElement) {
        press(window.tables.staticTexts["Papers"])
        for (opens, closes) in [("Report…", "Done"), ("Edit Folders…", "Cancel")] {
            let open = { self.press(window.buttons[opens]) }
            open()
            XCTAssertTrue(
                window.sheets.buttons[closes].waitForExistence(timeout: Self.timeout),
                "\(opens) opens")
            settleScreen()
            resizeSheet(on: window, close: closes, reopen: open)
            press(window.sheets.buttons[closes])
            XCTAssertTrue(
                window.sheets.firstMatch.waitForNonExistence(timeout: Self.timeout),
                "\(opens) closes")
        }
    }

    /// Drags the right side of the sheet on `window`, as its corners are round, opens it anew,
    /// and finds it as wide as it was left.
    @MainActor
    func resizeSheet(on window: XCUIElement, close: String, reopen: () -> Void) {
        let sheet = window.sheets.firstMatch
        let before = sheet.frame
        let side = sheet.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 0.5))
            .withOffset(CGVector(dx: -1, dy: 0))
        // `click(forDuration:thenDragTo:)` is the mouse drag; `press` is for touch.
        side.click(
            forDuration: Self.hold, thenDragTo: side.withOffset(CGVector(dx: Self.wider, dy: 0)),
            withVelocity: .slow, thenHoldForDuration: Self.hold)
        settleScreen()
        let after = sheet.frame
        XCTAssertGreaterThan(after.width, before.width, "the sheet can be made wider")
        press(sheet.buttons[close])
        XCTAssertTrue(sheet.waitForNonExistence(timeout: Self.timeout), "the sheet closes")
        reopen()
        XCTAssertTrue(sheet.waitForExistence(timeout: Self.timeout), "the sheet opens again")
        settleScreen()
        XCTAssertEqual(sheet.frame.width, after.width, accuracy: 1, "its size is kept")
    }
}
