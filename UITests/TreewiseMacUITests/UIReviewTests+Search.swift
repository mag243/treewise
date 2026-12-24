import XCTest

/// Searching in the UI review (ADR 0103, 0202): the bar with nothing asked, results with a
/// filter on, nothing found, results as icons, and in the half of a split window, where the
/// bar takes two rows. In English, Dutch and German, whose words differ in length.
extension UIReviewTests {
    @MainActor
    func testSearch() throws {
        for language in ["en", "nl", "de"] {
            let app = try launch(appearance: nil, with: ["-AppleLanguages", "(\(language))"])
            let window = app.windows.firstMatch
            app.typeKey("f", modifierFlags: .command)
            let subfolders = window.checkBoxes["searchSubfolders"]
            XCTAssertTrue(subfolders.waitForExistence(timeout: Self.timeout), "the bar comes")
            settleScreen()
            review(window, as: "search-bar-\(language)", appearance: nil)
            window.searchFields.firstMatch.typeText("acme")
            settleScreen()
            review(window, as: "search-nothing-\(language)", appearance: nil)
            press(subfolders)
            let found = window.tables.staticTexts["2026-01-15 Invoice Acme.pdf"]
            XCTAssertTrue(found.waitForExistence(timeout: Self.timeout), "found below")
            window.popUpButtons["searchKind"].click()
            app.typeKey(.downArrow, modifierFlags: [])
            app.typeKey(.downArrow, modifierFlags: [])
            app.typeKey(.return, modifierFlags: [])
            XCTAssertTrue(found.waitForExistence(timeout: Self.timeout), "they are PDFs")
            press(found)
            settleScreen()
            review(window, as: "search-results-\(language)", appearance: nil)
            app.typeKey("1", modifierFlags: .command)
            settleScreen()
            review(window, as: "search-icons-\(language)", appearance: nil)
            app.typeKey("2", modifierFlags: .command)
            app.typeKey("\\", modifierFlags: [.command, .control])
            settleScreen()
            app.typeKey("f", modifierFlags: .command)
            settleScreen()
            review(window, as: "search-split-\(language)", appearance: nil)
            app.terminate()
        }
    }
}
