import XCTest

/// The user's own commands (ADR 0155): made in Settings › Commands and run from Commands ▸
/// and ⌥⌃⌘T. The app runs confined, so `-TreewiseCommandLog` makes it note each command
/// with its folder instead of opening a terminal, and offer the commands while confined.
extension LaunchTests {
    /// The log beside the test's root that the app notes commands in.
    private func commandLog() throws -> URL {
        let root = try XCTUnwrap(self.root)
        return root.deletingLastPathComponent().appendingPathComponent(
            root.lastPathComponent + ".commands")
    }

    private func noted() throws -> String {
        (try? String(contentsOf: try commandLog(), encoding: .utf8)) ?? ""
    }

    /// Starts the app noting commands, and makes one in Settings: `name` running `command`.
    @MainActor
    private func launchWithCommand(_ name: String, _ command: String) throws -> XCUIApplication {
        let log = try commandLog()
        addTeardownBlock { try? FileManager.default.removeItem(at: log) }
        let app = try launchApp(["-TreewiseCommandLog", log.path])
        XCTAssertTrue(app.tables.staticTexts["Notes.md"].appeared(timeout: Self.launchTimeout))
        app.typeKey(",", modifierFlags: .command)
        let settings = app.windows[Self.settingsWindow]
        let tab = settings.toolbars.buttons["Commands"]
        XCTAssertTrue(tab.appeared(timeout: Self.launchTimeout), "Settings has a Commands tab")
        tab.click()
        settings.buttons["Add Command"].click()
        let nameField = settings.textFields["Name"]
        nameField.doubleClick()
        nameField.typeKey("a", modifierFlags: .command)
        nameField.typeText(name)
        let commandField = settings.textFields["Command"]
        commandField.click()
        commandField.typeText(command + "\r")
        return app
    }

    /// No two commands have the same name, as a menu could not tell them apart.
    @MainActor
    func testACommandCannotTakeAnotherCommandsName() throws {
        let app = try launchWithCommand("Checksums", "shasum {selection}")
        let settings = app.windows[Self.settingsWindow]
        let nameField = settings.textFields["Name"]
        let taken = settings.staticTexts["Another command has this name."]

        settings.buttons["Add Command"].click()
        XCTAssertTrue(
            app.eventually { nameField.value as? String == "New Command" },
            "the second command is chosen")
        settings.buttons["Add Command"].click()
        XCTAssertTrue(
            app.eventually { nameField.value as? String == "New Command 2" },
            "a new command gets a name no other has")

        nameField.doubleClick()
        nameField.typeKey("a", modifierFlags: .command)
        nameField.typeText("checksums")
        XCTAssertTrue(taken.appeared(timeout: Self.launchTimeout), "the name is another's")
        settings.textFields["Command"].click()

        XCTAssertTrue(
            app.eventually { nameField.value as? String != "checksums" && !taken.exists },
            "the field goes back to a name the command has")
    }

    @MainActor
    func testACommandRunsFromTheContextMenuWithTheSelection() throws {
        let app = try launchWithCommand("Checksums", "shasum {selection}")
        app.windows[Self.settingsWindow].typeKey("w", modifierFlags: .command)
        let window = app.windows.firstMatch
        let notes = window.tables.staticTexts["Notes.md"]

        notes.rightClick()
        let commands = window.tables.menus.firstMatch.menuItems["Commands"]
        XCTAssertTrue(commands.waitForExistence(timeout: Self.launchTimeout), "Commands ▸")
        commands.hover()
        let checksums = commands.menuItems["Checksums"]
        XCTAssertTrue(checksums.waitForExistence(timeout: Self.launchTimeout))
        checksums.click()

        let root = try XCTUnwrap(self.root)
        XCTAssertTrue(
            app.eventually { (try? self.noted()) == root.path + "\tshasum Notes.md\n" },
            "it runs in the folder shown, with the item's name")
    }

    @MainActor
    func testAnotherCommandAddedStartsEmpty() throws {
        let app = try launchWithCommand("First", "claude --continue")
        let settings = app.windows[Self.settingsWindow]
        settings.buttons["Add Command"].click()
        let field = settings.textFields["Command"]
        XCTAssertTrue(
            app.eventually { (field.value as? String)?.isEmpty == true },
            "the new command does not take the text of the one before")
        field.typeText("lazygit\r")
        XCTAssertEqual(field.value as? String, "lazygit")
    }

    @MainActor
    func testTheDefaultCommandRunsWithItsKey() throws {
        let app = try launchWithCommand("Here", "ls {folder:path}")
        app.windows[Self.settingsWindow].typeKey("w", modifierFlags: .command)
        let window = app.windows.firstMatch
        XCTAssertTrue(window.tables.staticTexts["Notes.md"].appeared(timeout: Self.launchTimeout))

        window.typeKey("t", modifierFlags: [.command, .control, .option])

        let root = try XCTUnwrap(self.root)
        XCTAssertTrue(
            app.eventually { (try? self.noted())?.hasSuffix("\tls \(root.path)\n") == true },
            "the first command made is the default, on ⌥⌃⌘T")
    }

    @MainActor
    func testEditCommandsOpensSettingsAtCommands() throws {
        let app = try launchWithCommand("Claude Code", "claude")
        app.windows[Self.settingsWindow].typeKey("w", modifierFlags: .command)
        let window = app.windows.firstMatch
        window.tables.staticTexts["Notes.md"].rightClick()
        let commands = window.tables.menus.firstMatch.menuItems["Commands"]
        XCTAssertTrue(commands.waitForExistence(timeout: Self.launchTimeout))
        commands.hover()
        commands.menuItems["Edit Commands…"].click()

        let settings = app.windows[Self.settingsWindow]
        XCTAssertTrue(
            settings.staticTexts["Commands"].appeared(timeout: Self.launchTimeout),
            "Settings opens at Commands")
    }

    @MainActor
    func testACommandWithAnUnknownKeywordIsMarkedAndNotOffered() throws {
        let app = try launchWithCommand("Broken", "echo {name}")
        let settings = app.windows[Self.settingsWindow]
        XCTAssertTrue(
            settings.staticTexts["{name} isn’t a keyword. Choose one from Insert Keyword."]
                .appeared(timeout: Self.launchTimeout), "the problem is said")
        settings.typeKey("w", modifierFlags: .command)
        let window = app.windows.firstMatch
        window.tables.staticTexts["Notes.md"].rightClick()
        let commands = window.tables.menus.firstMatch.menuItems["Commands"]
        XCTAssertTrue(commands.waitForExistence(timeout: Self.launchTimeout))
        commands.hover()
        XCTAssertTrue(commands.menuItems["No Commands Here"].waitForExistence(timeout: 2))
        XCTAssertFalse(commands.menuItems["Broken"].exists)
        app.typeKey(.escape, modifierFlags: [])
    }

    /// Starts the app noting commands, with `command` as if it came through sync.
    @MainActor
    private func launchWithSyncedCommand(_ command: String) throws -> XCUIApplication {
        let log = try commandLog()
        addTeardownBlock { try? FileManager.default.removeItem(at: log) }
        let app = try launchApp([
            "-TreewiseCommandLog", log.path, "-TreewiseSyncedCommand", command,
        ])
        XCTAssertTrue(app.tables.staticTexts["Notes.md"].appeared(timeout: Self.launchTimeout))
        return app
    }

    /// Chooses `name` in Commands ▸ of Notes.md's context menu.
    @MainActor
    private func choose(_ name: String, in window: XCUIElement) {
        window.tables.staticTexts["Notes.md"].rightClick()
        let commands = window.tables.menus.firstMatch.menuItems["Commands"]
        XCTAssertTrue(commands.waitForExistence(timeout: Self.launchTimeout))
        commands.hover()
        let item = commands.menuItems[name]
        XCTAssertTrue(item.waitForExistence(timeout: Self.launchTimeout))
        item.click()
    }

    @MainActor
    func testACommandFromSyncAsksOnceBeforeItRuns() throws {
        let app = try launchWithSyncedCommand("Here: ls {folder:path}")
        let window = app.windows.firstMatch
        choose("Here", in: window)

        let sheet = window.sheets.firstMatch
        XCTAssertTrue(
            sheet.staticTexts["“Here” Was Added Outside This Mac"]
                .appeared(timeout: Self.launchTimeout), "it asks first")
        XCTAssertEqual(try noted(), "", "nothing runs while it asks")
        sheet.buttons["Run"].click()
        let root = try XCTUnwrap(self.root)
        XCTAssertTrue(app.eventually { (try? self.noted()) == root.path + "\tls \(root.path)\n" })

        choose("Here", in: window)
        XCTAssertTrue(
            app.eventually { (try? self.noted())?.components(separatedBy: "\n").count == 3 },
            "once run, it runs without asking")
        XCTAssertFalse(window.sheets.firstMatch.exists)
    }

    @MainActor
    func testCancelRunsNothingAndRemoveCommandTakesItAway() throws {
        let app = try launchWithSyncedCommand("Here: ls {folder:path}")
        let window = app.windows.firstMatch
        choose("Here", in: window)
        let sheet = window.sheets.firstMatch
        XCTAssertTrue(sheet.buttons["Cancel"].appeared(timeout: Self.launchTimeout))
        sheet.buttons["Cancel"].click()

        choose("Here", in: window)
        XCTAssertTrue(
            sheet.buttons["Delete Command…"].appeared(timeout: Self.launchTimeout),
            "after Cancel it asks again")
        sheet.buttons["Delete Command…"].click()
        let confirm = window.sheets.firstMatch.buttons["Remove"]
        XCTAssertTrue(confirm.appeared(timeout: Self.launchTimeout), "it asks once more")
        confirm.click()

        XCTAssertEqual(try noted(), "")
        window.tables.staticTexts["Notes.md"].rightClick()
        let commands = window.tables.menus.firstMatch.menuItems["Commands"]
        XCTAssertTrue(commands.waitForExistence(timeout: Self.launchTimeout))
        commands.hover()
        XCTAssertTrue(commands.menuItems["Edit Commands…"].waitForExistence(timeout: 2))
        XCTAssertFalse(commands.menuItems["Here"].exists, "Delete Command removed it")
        app.typeKey(.escape, modifierFlags: [])
    }

    @MainActor
    func testApprovingInSettingsRunsWithoutAsking() throws {
        let app = try launchWithSyncedCommand("Here: ls {folder:path}")
        app.typeKey(",", modifierFlags: .command)
        let settings = app.windows[Self.settingsWindow]
        let tab = settings.toolbars.buttons["Commands"]
        XCTAssertTrue(tab.appeared(timeout: Self.launchTimeout))
        tab.click()
        XCTAssertTrue(
            settings.staticTexts["Added outside this Mac. Treewise asks before it runs."]
                .appeared(timeout: Self.launchTimeout), "Settings says it")
        settings.buttons["Approve"].click()
        settings.typeKey("w", modifierFlags: .command)

        let window = app.windows.firstMatch
        choose("Here", in: window)
        let root = try XCTUnwrap(self.root)
        XCTAssertTrue(app.eventually { (try? self.noted()) == root.path + "\tls \(root.path)\n" })
        XCTAssertFalse(window.sheets.firstMatch.exists, "approved, it runs without asking")
    }

    @MainActor
    func testTheContextMenuOffersNoCommandsWhileConfined() throws {
        let app = try launchApp()
        let notes = app.tables.staticTexts["Notes.md"]
        XCTAssertTrue(notes.appeared(timeout: Self.launchTimeout))
        notes.rightClick()
        let menu = app.tables.menus.firstMatch
        XCTAssertTrue(menu.menuItems["Open"].waitForExistence(timeout: Self.launchTimeout))
        XCTAssertFalse(menu.menuItems["Commands"].exists, "a shell is not offered (ADR 0019)")
        app.typeKey(.escape, modifierFlags: [])
    }
}
