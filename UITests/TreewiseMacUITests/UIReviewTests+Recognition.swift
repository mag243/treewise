import XCTest

/// The UI review's walk through the Recognition list (ADR 0159): part of
/// `tools/build.sh uireview settings`.
extension UIReviewTests {
    /// Settings › Names with the Recognition list's line, once Advanced File Name Patterns
    /// works, and its editor: a field with a word of the user's, then the sender names.
    @MainActor
    func reviewRecognition(in window: XCUIElement, app: XCUIApplication, appearance: String?) {
        open("Names", in: window)
        let edit = window.buttons["Edit…"]
        XCTAssertTrue(
            edit.waitForExistence(timeout: Self.timeout),
            "the Recognition list's line shows once the add-on that reads contents works")
        review(
            window, as: "settings-names-recognition", appearance: appearance,
            isSettingsPane: true)
        press(edit)
        let editor = app.windows["Recognition"]
        XCTAssertTrue(editor.waitForExistence(timeout: Self.timeout), "the editor opens")
        press(editor.buttons["Add"])
        editor.typeText("Fact.nr.\r")
        settleScreen()
        review(editor, as: "recognition-number", appearance: appearance)
        let senders = editor.tables["What to look for"].staticTexts["Sender names"]
        XCTAssertTrue(senders.waitForExistence(timeout: Self.timeout), "the senders are listed")
        press(senders)
        settleScreen()
        review(editor, as: "recognition-senders", appearance: appearance)
        press(editor.buttons["Done"])
        XCTAssertTrue(editor.waitForNonExistence(timeout: Self.timeout), "Done closes the editor")
    }
}
