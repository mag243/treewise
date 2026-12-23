import XCTest

/// Receive test versions (ADR 0201): in Settings › General only once ⌥ was held.
extension LaunchTests {
    @MainActor
    func testTestVersionsAreOfferedOnlyWithOptionHeld() throws {
        let root = try XCTUnwrap(self.root)
        let copies = root.deletingLastPathComponent().appendingPathComponent(
            root.lastPathComponent + "-folder-settings Backups")
        addTeardownBlock { try? FileManager.default.removeItem(at: copies) }
        let app = try launchApp()
        app.typeKey(",", modifierFlags: .command)
        let settings = app.windows[Self.settingsWindow]
        let general = settings.toolbars.buttons["General"]
        XCTAssertTrue(general.appeared(timeout: Self.launchTimeout))
        general.click()
        let receives = settings.checkBoxes["receivesTestVersions"]
        XCTAssertTrue(
            settings.checkBoxes["Show hidden files"].appeared(timeout: Self.launchTimeout))
        XCTAssertFalse(receives.exists, "nobody gets one by chance")

        settings.toolbars.buttons["Names"].click()
        XCUIElement.perform(withKeyModifiers: .option) { general.click() }
        XCTAssertTrue(receives.appeared(timeout: Self.launchTimeout), "⌥ shows it")
        receives.click()
        let turnOn = settings.sheets.buttons["Receive Test Versions"]
        XCTAssertTrue(turnOn.appeared(timeout: Self.launchTimeout), "it asks first")
        settings.sheets.buttons["Cancel"].click()
        XCTAssertTrue(app.eventually { receives.value as? Int == 0 }, "Cancel leaves it off")
        receives.click()
        XCTAssertTrue(turnOn.appeared(timeout: Self.launchTimeout))
        turnOn.click()
        XCTAssertTrue(app.eventually { receives.value as? Int == 1 }, "it is on")

        settings.toolbars.buttons["Names"].click()
        general.click()
        XCTAssertTrue(
            receives.appeared(timeout: Self.launchTimeout), "on, it shows without ⌥ too")
        XCTAssertTrue(
            settings.buttons["Restore Settings…"].exists, "with the copy made before")
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: copies.path).count, 1)
    }
}
