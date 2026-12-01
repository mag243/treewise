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

    /// Opens Suggest Names for the whole folder from a file's context menu, with the
    /// pattern's details open and the list as wide as the window.
    @MainActor
    func suggestNames(from file: XCUIElement, in app: XCUIApplication) -> XCUIElement {
        file.rightClick()
        app.windows.firstMatch.tables.menus.submenuItem(
            "For Whole Folder…", in: "Suggest Names"
        ).click()
        let review = app.windows.matching(NSPredicate(format: "title BEGINSWITH 'Suggest Names'"))
            .firstMatch
        XCTAssertTrue(review.waitForExistence(timeout: Self.timeout), "the overview")
        XCTAssertTrue(
            review.outlines.staticTexts["Payment reminder.pdf"].waitForExistence(
                timeout: Self.timeout), "the files to rename")
        let hidePreview = review.buttons["Hide Preview"]
        if hidePreview.exists { hidePreview.click() }
        return review
    }

    /// Points at the file whose name holds `text`, with its proposed name below it, so the
    /// viewer's eye goes there.
    @MainActor
    func point(at text: String, in review: XCUIElement) {
        let file = review.outlines.staticTexts.matching(
            NSPredicate(format: "value CONTAINS %@", text)
        ).firstMatch
        XCTAssertTrue(file.waitForExistence(timeout: Self.timeout), "a file with \(text)")
        file.hover()
        rest(Self.beat * 3)
    }

    /// Edits the proposed name of `file`, whose part Treewise cannot know the editor shows as
    /// `▮`, and types `text` in its place.
    @MainActor
    func fillIn(_ file: String, with text: String, in review: XCUIElement, app: XCUIApplication) {
        let row = review.outlines.staticTexts[file]
        XCTAssertTrue(row.waitForExistence(timeout: Self.timeout), file)
        row.doubleClick()
        let name = review.outlines.textFields.firstMatch
        XCTAssertTrue(
            app.eventually { (name.value(forKey: "hasKeyboardFocus") as? Bool) == true },
            "the name is edited")
        let value = name.value as? String ?? ""
        let gap = value.range(of: "▮", options: .backwards)
        XCTAssertNotNil(gap, "the proposal has a part to fill in: \(value)")
        let after = gap.map { value.distance(from: $0.upperBound, to: value.endIndex) } ?? 0
        // ⌘→ goes to the end of the line; End only scrolls in a Mac text field.
        name.typeKey(.rightArrow, modifierFlags: .command)
        for _ in 0..<after { name.typeKey(.leftArrow, modifierFlags: []) }
        name.typeKey(.delete, modifierFlags: [])
        name.typeText(text)
        pause()
        name.typeKey(.return, modifierFlags: [])
        pause()
    }

    /// Approves every proposed name and renames the files.
    @MainActor
    func approveAndRename(in review: XCUIElement, app: XCUIApplication) {
        review.buttons["Approve All"].click()
        pause()
        let rename = review.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Rename '"))
            .firstMatch
        XCTAssertTrue(rename.waitForExistence(timeout: Self.timeout), "the names are approved")
        rename.click()
        XCTAssertTrue(
            app.buttons["Undo Rename"].waitForExistence(timeout: Self.timeout), "the files renamed")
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
