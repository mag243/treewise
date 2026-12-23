import XCTest

/// Show History… opens a window with an item's commits and their changes (ADR 0153), in a
/// repository the test makes in its root; outside one, or for a file git ignores, it is not
/// offered.
extension LaunchTests {
    @MainActor
    func testShowHistoryShowsAFilesCommits() throws {
        let root = try XCTUnwrap(self.root)
        try TestGit.run(["init", "-q", "-b", "main"], in: root)
        try TestGit.run(["add", "-A"], in: root)
        try TestGit.run(["commit", "-q", "-m", "First notes"], in: root)
        try Data("changed".utf8).write(to: root.appendingPathComponent("Notes.md"))
        try TestGit.run(["commit", "-q", "-am", "Change the notes"], in: root)
        let app = try launchApp()
        let window = app.windows.firstMatch
        let notes = window.tables.staticTexts["Notes.md"]
        XCTAssertTrue(notes.appeared(timeout: Self.launchTimeout))
        XCTAssertTrue(
            window.staticTexts["gitBranch"].appeared(timeout: Self.launchTimeout),
            "the repository is found")

        notes.rightClick()
        let item = window.tables.menus.firstMatch.menuItems["Show History…"]
        XCTAssertTrue(item.waitForExistence(timeout: Self.launchTimeout), "offered")
        item.click()

        let history = app.windows.matching(identifier: "historyWindow").firstMatch
        XCTAssertTrue(history.appeared(timeout: Self.launchTimeout), "the history window opens")
        let commits = history.tables["historyCommits"]
        XCTAssertTrue(commits.staticTexts["Change the notes"].appeared(timeout: Self.launchTimeout))
        // The oldest commit comes once git is done, after those that show while it reads.
        XCTAssertTrue(
            commits.staticTexts["First notes"].appeared(timeout: Self.launchTimeout),
            "the older commit follows")
        XCTAssertEqual(history.title, "History of Notes.md — \(root.lastPathComponent)")
    }

    @MainActor
    func testShowHistoryIsNotOfferedForAFileGitIgnores() throws {
        let root = try XCTUnwrap(self.root)
        try Data("*.log\n".utf8).write(to: root.appendingPathComponent(".gitignore"))
        try Data("a log".utf8).write(to: root.appendingPathComponent("debug.log"))
        try TestGit.run(["init", "-q", "-b", "main"], in: root)
        try TestGit.run(["add", "-A"], in: root)
        try TestGit.run(["commit", "-q", "-m", "First notes"], in: root)
        let app = try launchApp()
        let window = app.windows.firstMatch
        let log = window.tables.staticTexts["debug.log"]
        XCTAssertTrue(log.appeared(timeout: Self.launchTimeout))
        XCTAssertTrue(
            window.staticTexts["gitBranch"].appeared(timeout: Self.launchTimeout),
            "the repository is found")

        log.rightClick()

        let menu = window.tables.menus.firstMatch
        XCTAssertTrue(menu.menuItems["Open"].waitForExistence(timeout: Self.launchTimeout))
        XCTAssertFalse(menu.menuItems["Show History…"].exists)
        app.typeKey(.escape, modifierFlags: [])
    }

    @MainActor
    func testShowHistoryIsNotOfferedOutsideARepository() throws {
        let app = try launchApp()
        let window = app.windows.firstMatch
        let notes = window.tables.staticTexts["Notes.md"]
        XCTAssertTrue(notes.appeared(timeout: Self.launchTimeout))

        notes.rightClick()

        let menu = window.tables.menus.firstMatch
        XCTAssertTrue(menu.menuItems["Open"].waitForExistence(timeout: Self.launchTimeout))
        XCTAssertFalse(menu.menuItems["Show History…"].exists)
        app.typeKey(.escape, modifierFlags: [])
    }
}
