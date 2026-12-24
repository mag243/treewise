import XCTest

/// The details pane says a folder's pattern and what Smart Filing does with the folder
/// (ADR 0188, ADR 0195), at the end of the walk through Smart Filing.
extension UIReviewTests {
    /// Looks at a folder learned from through the one above it, one of copies and one
    /// watched; the window shows Inbox, beside Papers.
    @MainActor
    func reviewFolderDetails(in app: XCUIApplication, appearance: String?) {
        let window = app.windows.firstMatch
        app.typeKey("p", modifierFlags: [.command, .shift])
        goUp(to: "Papers", in: app)
        app.go(to: "Papers/2028", timeout: Self.timeout)
        reviewDetails(
            of: "Salary", saying: "Treewise learns from this folder", in: window, appearance)
        XCTAssertTrue(
            window.groups["Details"].staticTexts["Name pattern"].exists,
            "Salary has a pattern of its own")
        goUp(to: "Accountant", in: app)
        reviewDetails(
            of: "Accountant",
            saying: "Treewise does not learn from this folder: its documents look like copies",
            in: window, appearance)
        XCTAssertFalse(
            window.groups["Details"].staticTexts["Name pattern"].exists,
            "a pattern that is not kept is not said")
        goUp(to: "Inbox", in: app)
        reviewDetails(of: "Inbox", saying: "Treewise watches this folder", in: window, appearance)
        app.typeKey("p", modifierFlags: [.command, .shift])
    }

    /// Selects a folder in the list and looks at what the pane says of it.
    @MainActor
    private func reviewDetails(
        of folder: String, saying role: String, in window: XCUIElement, _ appearance: String?
    ) {
        press(window.tables.staticTexts[folder])
        let details = window.groups["Details"]
        XCTAssertTrue(
            details.staticTexts[role].waitForExistence(timeout: Self.timeout),
            "the details of \(folder) say: \(role)")
        settleScreen()
        review(window, as: "smart-filing-details-\(slug(folder))", appearance: appearance)
    }

    /// Goes to the folder above, where `folder` is in the list.
    @MainActor
    private func goUp(to folder: String, in app: XCUIApplication) {
        app.typeKey(.upArrow, modifierFlags: .command)
        XCTAssertTrue(
            app.windows.firstMatch.tables.staticTexts[folder].waitForExistence(
                timeout: Self.timeout), "the folder above shows \(folder)")
    }
}
