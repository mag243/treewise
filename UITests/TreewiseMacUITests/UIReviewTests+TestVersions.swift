import XCTest

/// Receive test versions in the UI review (ADR 0103, 0201), which shows only with ⌥ held.
extension UIReviewTests {
    @MainActor
    func testTestVersions() throws {
        let copies = settingsFolder(of: try XCTUnwrap(root)).path + " Backups"
        addTeardownBlock { try? FileManager.default.removeItem(atPath: copies) }
        for language in ["en", "nl", "de"] {
            let app = try launch(appearance: nil, with: ["-AppleLanguages", "(\(language))"])
            app.typeKey(",", modifierFlags: .command)
            let window = app.windows[Self.settingsWindow]
            XCTAssertTrue(window.waitForExistence(timeout: Self.timeout), "Settings opens")
            // The tabs' names differ per language, their order does not.
            let tabs = window.toolbars.buttons
            press(tabs.element(boundBy: 1))
            XCUIElement.perform(withKeyModifiers: .option) { tabs.element(boundBy: 0).click() }
            let receives = window.checkBoxes["receivesTestVersions"]
            XCTAssertTrue(receives.waitForExistence(timeout: Self.timeout), "⌥ shows it")
            press(receives)
            let turnOn = window.sheets.buttons.matching(identifier: "action-button-1").firstMatch
            XCTAssertTrue(turnOn.waitForExistence(timeout: Self.timeout), "it asks first")
            settleScreen()
            review(window, as: "settings-test-versions-ask-\(language)", appearance: nil)
            press(turnOn)
            let restore = window.buttons["restoreSettings"]
            XCTAssertTrue(restore.waitForExistence(timeout: Self.timeout), "a copy is made")
            settleScreen()
            review(
                window, as: "settings-test-versions-\(language)", appearance: nil,
                isSettingsPane: true)
            press(restore)
            XCTAssertTrue(turnOn.waitForExistence(timeout: Self.timeout), "it asks first")
            settleScreen()
            review(window, as: "settings-test-versions-restore-\(language)", appearance: nil)
            app.terminate()
        }
    }
}
