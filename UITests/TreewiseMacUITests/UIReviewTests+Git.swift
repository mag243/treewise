import XCTest

/// The UI review's walk through git status (ADR 0149): `tools/build.sh uireview git`. The
/// review's root made a repository with an item in each state: the list with its Git
/// column, the branch and the sidebar's mark, the icon view, and a file's history. Two folders
/// have a name pattern, one of them in conflict too, so both marks show on one icon (ADR 0195).
extension UIReviewTests {
    @MainActor
    func testGit() throws {
        try makeRepository()
        try seedPatterns()
        try eachAppearance(git)
    }

    private static let taxPattern = "Tax {date:yyyy-MM-dd}"

    private func seedPatterns() throws {
        let root = try XCTUnwrap(self.root)
        for folder in ["Documents", "Projects"] {
            try seedPattern(
                Self.taxPattern, module: "me.m-domain.treewise.file-name-patterns",
                for: root.appendingPathComponent(folder), id: "uireview-git-\(folder)", root: root)
        }
    }

    @MainActor
    private func git(appearance: String?) throws {
        let app = try launch(appearance: appearance)
        let window = app.windows.firstMatch
        XCTAssertTrue(
            window.tables.images["Git: modified"].waitForExistence(timeout: Self.timeout),
            "the changed file shows its badge")
        let pattern = "Name pattern: \(Self.taxPattern)"
        for place in [window.tables, window.outlines] {
            XCTAssertTrue(
                place.images[pattern].firstMatch.waitForExistence(timeout: Self.timeout),
                "a folder with a pattern has its mark in the list and in the sidebar")
        }
        XCTAssertTrue(
            window.tables.images["Git: ignored"].exists, "a dimmed icon says why, without a badge")
        showGitColumn(in: window, app: app)
        settleScreen()
        review(window, as: "git-list", appearance: appearance)
        pointAtMarks(in: window, app)
        app.typeKey("1", modifierFlags: .command)
        settleScreen()
        XCTAssertTrue(
            window.collectionViews.images[pattern].firstMatch.exists, "and in the icon view")
        review(window, as: "git-icons", appearance: appearance)
        app.typeKey("2", modifierFlags: .command)
        reviewHistory(in: app, appearance: appearance)
    }

    /// An icon with both marks has one tooltip. macOS gives a test no text of it: its words are
    /// those of the marks' labels, which `IconMarksTests` checks.
    @MainActor
    private func pointAtMarks(in window: XCUIElement, _ app: XCUIApplication) {
        window.tables.images["Git: conflict"].firstMatch.hover()
        XCTAssertTrue(
            app.helpTags.firstMatch.waitForExistence(timeout: Self.timeout),
            "an icon with marks has a tooltip")
        XCTAssertEqual(app.helpTags.count, 1, "one tooltip for both marks")
        window.tables.staticTexts["Notes.md"].hover()
    }

    /// Shows the Git column from the headers' menu, unless an earlier walk showed it.
    @MainActor
    private func showGitColumn(in window: XCUIElement, app: XCUIApplication) {
        let table = window.tables.firstMatch
        guard !table.buttons["Git"].exists else { return }
        table.buttons["Size"].rightClick()
        let item = app.menuItems["Git"]
        XCTAssertTrue(item.waitForExistence(timeout: Self.timeout), "the headers' menu")
        item.click()
        XCTAssertTrue(table.buttons["Git"].waitForExistence(timeout: Self.timeout), "shown")
    }

    /// Makes the root a repository: Notes.md modified, Ideas.md new, debug.log ignored,
    /// Plan.md renamed and changed at length, and a merge that left a scan in
    /// Documents/Taxes in conflict, on main without upstream.
    private func makeRepository() throws {
        let root = try XCTUnwrap(self.root)
        let scan = root.appendingPathComponent("Documents/Taxes/scan0001.pdf")
        try TestGit.run(["init", "-q", "-b", "main"], in: root)
        try Data("*.log\n".utf8).write(to: root.appendingPathComponent(".gitignore"))
        try TestGit.run(["add", "-A"], in: root)
        try TestGit.run(["commit", "-q", "-m", "first"], in: root)
        try makePlan(in: root)
        try TestGit.run(["switch", "-q", "-c", "other"], in: root)
        try Data("theirs".utf8).write(to: scan)
        try TestGit.run(["commit", "-q", "-am", "theirs"], in: root)
        try TestGit.run(["switch", "-q", "main"], in: root)
        try Data("ours".utf8).write(to: scan)
        try TestGit.run(["commit", "-q", "-am", "ours"], in: root)
        try TestGit.run(["merge", "-q", "other"], in: root, allowingFailure: true)
        try Data("changed".utf8).write(to: root.appendingPathComponent("Notes.md"))
        try Data("invented".utf8).write(to: root.appendingPathComponent("Ideas.md"))
        try Data("invented".utf8).write(to: root.appendingPathComponent("debug.log"))
    }

    /// Plan.md's history: Draft.md committed, renamed to Plan.md, then written out at more
    /// length than a diff shows at first, so its history has a rename band and Show All.
    private func makePlan(in root: URL) throws {
        try Data("a draft\n".utf8).write(to: root.appendingPathComponent("Draft.md"))
        try TestGit.run(["add", "Draft.md"], in: root)
        try TestGit.run(["commit", "-q", "-m", "draft"], in: root)
        try TestGit.run(["mv", "Draft.md", "Plan.md"], in: root)
        try TestGit.run(["commit", "-q", "-m", "rename the draft"], in: root)
        let lines = (1...Self.planLines).map { "Line \($0) of the plan\n" }.joined()
        try Data(lines.utf8).write(to: root.appendingPathComponent("Plan.md"))
        try TestGit.run(["commit", "-q", "-am", "write the plan out"], in: root)
    }

    /// Lines enough for a diff beyond the part the history window shows at first.
    private static let planLines = 30_000
}
