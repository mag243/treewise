import XCTest

/// The UI review's walk through the Recognition list (ADR 0159): part of
/// `tools/build.sh uireview settings`.
extension UIReviewTests {
    /// The editor with Treewise's own words of two languages unfolded, then one folded
    /// again: Done stays whole at the window's foot, and no room is left between the
    /// groups. Alone: `tools/build.sh uireview testRecognitionLanguages`.
    @MainActor
    func testRecognitionLanguages() throws {
        // English and Dutch as the Mac's languages, whatever the Mac that runs this has.
        let app = try launch(appearance: nil, with: ["-AppleLanguages", "(en, nl)"])
        _ = startTrials(in: app)
        app.typeKey(",", modifierFlags: .command)
        let window = app.windows[Self.settingsWindow]
        XCTAssertTrue(window.waitForExistence(timeout: Self.timeout), "Settings opens")
        open("Names", in: window)
        let edit = window.buttons["Edit…"]
        XCTAssertTrue(edit.waitForExistence(timeout: Self.timeout), "the Recognition list's line")
        press(edit)
        let editor = app.windows["Recognition"]
        XCTAssertTrue(editor.waitForExistence(timeout: Self.timeout), "the editor opens")
        let dutch = editor.disclosureTriangles["Nederlands"]
        XCTAssertTrue(dutch.waitForExistence(timeout: Self.timeout), "Dutch has words of its own")
        press(editor.disclosureTriangles["English"])
        press(dutch)
        settleScreen()
        let unfolded = room(before: dutch, in: editor)
        review(editor, as: "recognition-languages-unfolded", appearance: nil)
        press(dutch)
        settleScreen()
        let folded = room(before: dutch, in: editor)
        var found: [UIReviewFinding] = []
        if abs(folded - unfolded) > 1 {
            found.append(
                UIReviewFinding(
                    check: "roomChanged", element: "disclosure triangle \"Nederlands\"",
                    detail: "\(folded) above it with its words folded, \(unfolded) unfolded"))
        }
        review(editor, as: "recognition-languages-one-folded", appearance: nil, also: found)
        press(editor.buttons["Done"])
        XCTAssertTrue(editor.waitForNonExistence(timeout: Self.timeout), "Done closes the editor")
        app.terminate()
    }

    /// The room between the English words and the group under them: what stays the same
    /// whether that group shows its words or not.
    @MainActor
    private func room(before group: XCUIElement, in editor: XCUIElement) -> CGFloat {
        let words = editor.staticTexts.matching(
            NSPredicate(format: "value BEGINSWITH %@", "Invoice number")
        ).firstMatch
        XCTAssertTrue(words.exists, "the English words show")
        return group.frame.minY - words.frame.maxY
    }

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
