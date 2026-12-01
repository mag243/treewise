import XCTest

/// The steps the demo videos' scenes are made of (ADR 0158).
extension DemoVideoTests {
    /// Opens a folder of the list with a double click and waits for the window to show it.
    @MainActor
    func open(_ folder: String, in list: XCUIElement) {
        let row = list.staticTexts[folder]
        XCTAssertTrue(row.waitForExistence(timeout: Self.timeout), folder)
        row.doubleClick()
        XCTAssertTrue(
            XCUIApplication().windows(titled: folder).firstMatch.waitForExistence(
                timeout: Self.timeout), "the window shows \(folder)")
        pause()
    }

    /// Cuts a file of the list with the command bar, goes to a folder in the tree and
    /// pastes it there, and selects it.
    @MainActor
    func cutAndPaste(_ file: String, to folder: String, in window: XCUIElement) {
        let list = window.tables.firstMatch
        let item = list.staticTexts[file]
        XCTAssertTrue(item.waitForExistence(timeout: Self.timeout))
        item.click()
        pause()
        window.buttons["Cut"].firstMatch.click()
        pause()
        let target = window.outlines.staticTexts[folder]
        XCTAssertTrue(target.waitForExistence(timeout: Self.timeout), "the tree shows \(folder)")
        target.click()
        XCTAssertTrue(
            XCUIApplication().windows(titled: folder).firstMatch.waitForExistence(
                timeout: Self.timeout), "the window shows \(folder)")
        pause()
        window.buttons["Paste"].firstMatch.click()
        let pasted = list.staticTexts[file]
        XCTAssertTrue(pasted.waitForExistence(timeout: Self.timeout), "the file moved")
        pasted.click()
        pause()
    }

    /// Splits the window with the command bar's Split View button, an on and off button.
    @MainActor
    func split(_ window: XCUIElement) {
        let button = window.checkBoxes["Split View"]
        XCTAssertTrue(button.waitForExistence(timeout: Self.timeout), "the Split View button")
        button.click()
        XCTAssertTrue(
            XCUIApplication().eventually { window.tables.count == 2 }, "two halves")
        pause()
    }

    /// Shows the other disk in the right half and drags a file of the left half there,
    /// holding over the target so the copy badge shows.
    @MainActor
    func dragToOtherDisk(_ file: String, in window: XCUIElement) {
        let left = window.tables.element(boundBy: 0)
        let right = window.tables.element(boundBy: 1)
        let volume = window.outlines.staticTexts["T7"]
        XCTAssertTrue(volume.waitForExistence(timeout: Self.timeout))
        volume.click()
        XCTAssertTrue(
            right.staticTexts["Footage"].waitForExistence(timeout: Self.timeout),
            "the right half shows T7")
        pause()
        let centre = CGVector(dx: 0.5, dy: 0.5)
        let below = CGVector(dx: 0.5, dy: 0.75)
        left.staticTexts[file].coordinate(withNormalizedOffset: centre).click(
            forDuration: Self.dragPress, thenDragTo: right.coordinate(withNormalizedOffset: below),
            withVelocity: .default, thenHoldForDuration: Self.dragHold)
        XCTAssertTrue(
            right.staticTexts[file].waitForExistence(timeout: Self.timeout),
            "the drag to the other disk copied the file")
    }

    /// Opens a file's history from its context menu and waits for the window.
    @MainActor
    func showHistory(of file: XCUIElement, in app: XCUIApplication) -> XCUIElement {
        file.rightClick()
        let item = app.windows.firstMatch.tables.menus.firstMatch.menuItems["Show History…"]
        XCTAssertTrue(item.waitForExistence(timeout: Self.timeout), "Show History…")
        item.click()
        let history = app.windows.matching(identifier: "historyWindow").firstMatch
        XCTAssertTrue(history.waitForExistence(timeout: Self.timeout), "the history window")
        return history
    }

    /// Makes a command in Settings › Commands, in the scene, and closes Settings.
    @MainActor
    func addCommand(_ name: String, _ command: String, in app: XCUIApplication, scene: Scene) {
        // ⌘, rather than the menu, which opens outside the window the video shows.
        app.typeKey(",", modifierFlags: .command)
        let settings = app.windows["TreewiseSettings"]
        let tab = settings.toolbars.buttons["Commands"]
        XCTAssertTrue(tab.waitForExistence(timeout: Self.timeout), "Settings has a Commands tab")
        tab.click()
        scene.include(settings.frame)
        pause()
        settings.buttons["Add Command"].click()
        let nameField = settings.textFields["Name"]
        nameField.doubleClick()
        nameField.typeKey("a", modifierFlags: .command)
        nameField.typeText(name)
        let commandField = settings.textFields["Command"]
        commandField.click()
        commandField.typeText(command + "\r")
        pause()
        settings.buttons[XCUIIdentifierCloseWindow].click()
        pause()
    }
}
