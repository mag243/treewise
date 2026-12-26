import XCTest

/// The window that chooses a folder (ADR 0204): what goes along with Move to and Copy to,
/// where to, and the way there and back afterwards.
extension LaunchTests {
    /// Starts the app on a folder with two scans and a folder, beside one to send them to.
    @MainActor
    private func launchWithScans() throws -> (XCUIApplication, XCUIElement) {
        let root = try XCTUnwrap(self.root)
        for path in ["Inbox/Club papers", "Projects/Customers/Acme"] {
            try FileManager.default.createDirectory(
                at: root.appendingPathComponent(path), withIntermediateDirectories: true)
        }
        for name in ["Scan 1.txt", "Scan 2.txt"] {
            try Data("invented".utf8).write(to: root.appendingPathComponent("Inbox/\(name)"))
        }
        let app = try launchApp()
        let window = app.windows.firstMatch
        let inbox = window.tables.staticTexts["Inbox"]
        XCTAssertTrue(inbox.appeared(timeout: Self.launchTimeout))
        inbox.doubleClick()
        let scan = window.tables.staticTexts["Scan 1.txt"]
        XCTAssertTrue(scan.appeared(timeout: Self.launchTimeout))
        return (app, window)
    }

    /// Opens Choose Folder… in `menu` for the item `name`, and waits for the sheet.
    @MainActor
    private func choose(_ menu: String, for name: String, in window: XCUIElement) -> XCUIElement {
        window.tables.staticTexts[name].rightClick()
        window.tables.menus.submenuItem("Choose Folder…", in: menu).firstMatch.click()
        let sheet = window.sheets.firstMatch
        XCTAssertTrue(
            sheet.searchFields["folderChooserField"].appeared(timeout: Self.launchTimeout),
            "the sheet opens")
        return sheet
    }

    @MainActor
    private func exists(_ path: String) -> Bool {
        guard let root else { return false }
        return FileManager.default.fileExists(atPath: root.appendingPathComponent(path).path)
    }

    @MainActor
    func testMoveToTakesWhatIsCheckedWhereTheFieldSaysAndBack() throws {
        let (app, window) = try launchWithScans()
        let sheet = choose("Move to", for: "Scan 1.txt", in: window)
        let confirm = sheet.buttons["folderChooserConfirm"]
        XCTAssertFalse(confirm.isEnabled, "they are in the folder shown already")
        let items = sheet.tables["folderChooserItems"]
        XCTAssertEqual(items.checkBoxes["Scan 1.txt"].value as? Int, 1)
        items.checkBoxes["Club papers"].click()
        XCTAssertTrue(sheet.staticTexts["Move 2 Items"].appeared(timeout: Self.launchTimeout))

        sheet.searchFields["folderChooserField"].click()
        app.typeText("acme")
        XCTAssertTrue(app.eventually { confirm.isEnabled }, "the folder found can be chosen")
        app.typeKey(.return, modifierFlags: [])
        XCTAssertTrue(
            app.eventually {
                self.exists("Projects/Customers/Acme/Scan 1.txt")
                    && self.exists("Projects/Customers/Acme/Club papers")
            }, "Return moves both at once")
        let list = window.tables.firstMatch
        XCTAssertTrue(list.staticTexts["Scan 2.txt"].exists, "the window stays where it was")

        let undo = window.links["Undo"]
        XCTAssertTrue(undo.appeared(timeout: Self.launchTimeout), "the way back is offered")
        undo.click()
        XCTAssertTrue(app.eventually { self.exists("Inbox/Scan 1.txt") }, "Undo puts them back")
        XCTAssertTrue(app.eventually { !undo.exists })
    }

    @MainActor
    func testCopyToBrowsesIntoAFolderAndGoToFollows() throws {
        let (app, window) = try launchWithScans()
        let sheet = choose("Copy to", for: "Scan 2.txt", in: window)
        let folders = sheet.tables["folderChooserFolders"]
        folders.staticTexts["Club papers"].doubleClick()
        let target = sheet.staticTexts["folderChooserTarget"]
        XCTAssertTrue(
            app.eventually { (target.value as? String)?.hasSuffix("Club papers") == true },
            "the line says where to")
        sheet.buttons["folderChooserConfirm"].click()
        XCTAssertTrue(app.eventually { self.exists("Inbox/Club papers/Scan 2.txt") }, "copied")
        XCTAssertTrue(exists("Inbox/Scan 2.txt"), "the first one stays")

        let goTo = window.links["Go to “Club papers”"]
        XCTAssertTrue(goTo.appeared(timeout: Self.launchTimeout))
        goTo.click()
        XCTAssertTrue(
            app.eventually { !window.tables.staticTexts["Scan 1.txt"].exists },
            "the window shows where it went")
    }

    @MainActor
    func testANewFolderIsNamedInPlaceAndTaken() throws {
        let (app, window) = try launchWithScans()
        let sheet = choose("Move to", for: "Scan 1.txt", in: window)
        sheet.buttons["New Folder"].click()
        let name = sheet.textFields["folderChooserNewName"]
        XCTAssertTrue(name.appeared(timeout: Self.launchTimeout), "its name is asked in its row")
        app.typeText("Letters\r")
        XCTAssertTrue(app.eventually { self.exists("Inbox/Letters") })
        XCTAssertTrue(sheet.exists, "Return names it and moves nothing yet")
        XCTAssertTrue(exists("Inbox/Scan 1.txt"))
        let confirm = sheet.buttons["folderChooserConfirm"]
        XCTAssertTrue(app.eventually { confirm.isEnabled }, "the new folder is selected")
        confirm.click()
        XCTAssertTrue(app.eventually { self.exists("Inbox/Letters/Scan 1.txt") })
    }

    /// What goes along gets two fifths of the width and where to three; from there only the
    /// user moves the line, not what the lists show or the field finds (ADR 0204).
    @MainActor
    func testTheLineBetweenTheListsStaysWhereItIsPut() throws {
        let long = "Letters and agreements with the housing association about the roof 2026"
        try FileManager.default.createDirectory(
            at: try XCTUnwrap(root).appendingPathComponent("Inbox/\(long)/\(long) again"),
            withIntermediateDirectories: true)
        let (app, window) = try launchWithScans()
        let sheet = choose("Move to", for: "Scan 1.txt", in: window)
        let items = sheet.tables["folderChooserItems"]
        let first = items.frame.width
        let share = first / sheet.frame.width
        XCTAssertTrue((0.33...0.42).contains(share), "where to gets the most room: \(share)")

        let line = sheet.splitters.firstMatch
        let divider = line.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let drag: CGFloat = 60
        divider.click(
            forDuration: 0.5, thenDragTo: divider.withOffset(CGVector(dx: -drag, dy: 0)))
        XCTAssertTrue(
            app.eventually { items.frame.width < first - drag / 2 }, "the line can be dragged")
        let dragged = items.frame.width
        let field = sheet.searchFields["folderChooserField"]
        field.click()
        app.typeText("housing")
        XCTAssertTrue(
            sheet.buttons["goToFolderRow"].firstMatch.appeared(timeout: Self.launchTimeout))
        XCTAssertEqual(items.frame.width, dragged, accuracy: 2, "what is found moves nothing")
        app.typeKey(.escape, modifierFlags: [])
        sheet.tables["folderChooserFolders"].staticTexts[long].doubleClick()
        XCTAssertTrue(
            sheet.staticTexts["\(long) again"].appeared(timeout: Self.launchTimeout))
        XCTAssertEqual(items.frame.width, dragged, accuracy: 2, "nor does a folder's list")
    }

    @MainActor
    func testEscapeClosesTheListFirstAndThenTheSheet() throws {
        let (app, window) = try launchWithScans()
        let sheet = choose("Move to", for: "Scan 1.txt", in: window)
        sheet.searchFields["folderChooserField"].click()
        app.typeText("acme")
        let row = sheet.buttons["goToFolderRow"].firstMatch
        XCTAssertTrue(row.appeared(timeout: Self.launchTimeout))
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(app.eventually { !row.exists }, "the list closes")
        XCTAssertTrue(sheet.exists)
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(app.eventually { !sheet.exists }, "the sheet closes")
        XCTAssertTrue(exists("Inbox/Scan 1.txt"), "and nothing moved")
    }
}
