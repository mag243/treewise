import XCTest

/// The UI review's walk through a file's history (ADR 0153), part of `tools/build.sh
/// uireview git`: the history window of the changed Notes.md with its uncommitted changes,
/// then a commit chosen, and Last Changes in the details pane.
extension UIReviewTests {
    @MainActor
    func reviewHistory(in app: XCUIApplication, appearance: String?) {
        let window = app.windows.firstMatch
        let notes = window.tables.staticTexts["Notes.md"]
        XCTAssertTrue(notes.waitForExistence(timeout: Self.timeout))
        press(notes, .rightClick)
        let item = window.tables.menus.firstMatch.menuItems["Show History…"]
        XCTAssertTrue(item.waitForExistence(timeout: Self.timeout), "Show History… is offered")
        item.click()
        let history = app.windows.matching(identifier: "historyWindow").firstMatch
        XCTAssertTrue(history.waitForExistence(timeout: Self.timeout), "the history window")
        let commits = history.tables["historyCommits"]
        XCTAssertTrue(
            commits.staticTexts["Uncommitted changes"].waitForExistence(timeout: Self.timeout))
        settleScreen()
        review(history, as: "git-history", appearance: appearance)
        let first = commits.staticTexts["first"]
        XCTAssertTrue(first.waitForExistence(timeout: Self.timeout), "the first commit")
        press(first)
        settleScreen()
        review(history, as: "git-history-commit", appearance: appearance)
        history.typeKey("w", modifierFlags: .command)
        XCTAssertTrue(history.waitForNonExistence(timeout: Self.timeout), "closed")
        // Notes.md is still selected; a click on its name would start renaming it.
        app.typeKey("p", modifierFlags: [.command, .shift])
        let lastChanges = window.groups["Details"].staticTexts["Last Changes"]
        XCTAssertTrue(lastChanges.waitForExistence(timeout: Self.timeout), "Last Changes shows")
        XCTAssertTrue(
            window.groups["Details"].buttons["first"].waitForExistence(timeout: Self.timeout))
        settleScreen()
        review(window, as: "git-details", appearance: appearance)
        app.typeKey("p", modifierFlags: [.command, .shift])
    }
}
