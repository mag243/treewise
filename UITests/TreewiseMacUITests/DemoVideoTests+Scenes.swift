import XCTest

/// The demo videos' scenes (ADR 0158), each with captions that say what happens.
extension DemoVideoTests {
    /// What Treewise does as Explorer does: into a folder and the tree follows, an invoice
    /// cut and pasted into another folder from the command bar, then the window split and
    /// the invoice dragged to the other disk, which copies it.
    @MainActor
    func explorer(dark: Bool) throws {
        let app = try launch(dark: dark)
        let window = app.windows.firstMatch
        let list = window.tables.firstMatch
        let scene = begin("explorer", dark: dark, window: window)

        caption("Open a folder and the tree follows", in: scene)
        open("Documents", in: list)
        open("Invoices", in: list)
        caption("Cut and paste, as in Explorer", in: scene)
        cutAndPaste("Invoice 2026-09.pdf", to: "Administration", in: window)
        caption("Split View: two folders side by side", in: scene)
        split(window)
        caption("Drag to another disk to copy", in: scene)
        dragToOtherDisk("Invoice 2026-09.pdf", in: window)
        end(scene)
    }

    /// A repository's git status on its icons and the branch in the status bar, then a
    /// file's history and one of its commits. The window is taller than in the other
    /// scenes, so the history window, which AppKit centres a little above the middle of
    /// the screen, opens inside it and the video shows no desktop around it.
    @MainActor
    func git(dark: Bool) throws {
        let app = try launch(dark: dark, size: Self.tallWindowSize)
        let window = app.windows.firstMatch
        app.go(to: "Projects/Treewise", timeout: Self.timeout)
        let list = window.tables.firstMatch
        XCTAssertTrue(
            window.staticTexts["gitBranch"].waitForExistence(timeout: Self.timeout), "the branch")
        let readme = list.staticTexts["README.md"]
        let scene = begin("git", dark: dark, window: window)

        caption("Git status on every file, the branch below", in: scene)
        rest(Self.beat * 2)
        readme.click()
        pause()
        caption("Show History: a file's commits", in: scene)
        let history = showHistory(of: readme, in: app)
        XCTAssertTrue(
            window.frame.contains(history.frame), "the history inside the window: \(history.frame)")
        pause()
        let commit = history.tables["historyCommits"].staticTexts["Describe how to install"]
        XCTAssertTrue(commit.waitForExistence(timeout: Self.timeout), "the commit")
        commit.click()
        caption("And what each commit changed", in: scene)
        rest(Self.beat * 3)
        end(scene)
    }

    /// Suggest Names on a folder of tax letters: the pattern its names follow found, a name
    /// with a typo offered written right, letters and a scan without a pattern offered a name
    /// in it, one name added to by hand, and the names approved and applied. The window is tall, as for the git scene,
    /// so the overview opens inside it.
    @MainActor
    func names(dark: Bool) throws {
        let app = try launch(dark: dark, size: Self.tallWindowSize)
        let window = app.windows.firstMatch
        app.go(to: "Documents/Taxes", timeout: Self.timeout)
        let list = window.tables.firstMatch
        // The list's first file, so its context menu opens inside the window.
        let first = list.staticTexts["2023.04.24 Tax Office - VAT 2023.Q1.pdf"]
        XCTAssertTrue(first.waitForExistence(timeout: Self.timeout))
        let scene = begin("names", dark: dark, window: window)

        caption("A folder whose names follow a pattern", in: scene)
        rest(Self.beat * 2)
        caption("Suggest Names finds the pattern", in: scene)
        let review = suggestNames(from: first, in: app)
        XCTAssertTrue(
            window.frame.contains(review.frame), "the overview inside the window: \(review.frame)")
        rest(Self.beat * 2)
        caption("Typos come back written right", in: scene)
        point(at: "Tax Ofice", in: review)
        caption("Other letters get a name in the pattern", in: scene)
        point(at: "Payment reminder.pdf", in: review)
        caption("A scan gets a name too", in: scene)
        point(at: "scan0042.pdf", in: review)
        caption("Or type your own", in: scene)
        add(" VAT 2025.Q4", toTheNameOf: "Payment reminder.pdf", in: review, app: app)
        caption("You approve, then it renames", in: scene)
        approveAndRename(in: review, app: app)
        // Approve All takes the name typed too, so all four letters are renamed.
        XCTAssertTrue(
            review.staticTexts["4 items renamed"].waitForExistence(timeout: Self.timeout),
            "every letter renamed")
        rest(Self.beat * 2)
        end(scene)
    }

    /// The user's own command: made in Settings › Commands, then run on a folder from its
    /// context menu. The command is noted instead of run (`-TreewiseCommandLog`), and a
    /// picture of the terminal it opens shows what it does, without the Mac's own prompt.
    @MainActor
    func commands(dark: Bool) throws {
        let app = try launch(dark: dark, noting: true)
        let window = app.windows.firstMatch
        app.go(to: "Projects/Treewise", timeout: Self.timeout)
        let list = window.tables.firstMatch
        XCTAssertTrue(list.staticTexts["Sources"].waitForExistence(timeout: Self.timeout))
        let scene = begin("commands", dark: dark, window: window)

        caption("Keep your own terminal commands", in: scene)
        addCommand("Claude", "claude", in: app, scene: scene)
        caption("Run one on any folder", in: scene)
        let sources = list.staticTexts["Sources"]
        sources.rightClick()
        let commands = list.menus.firstMatch.menuItems["Commands"]
        XCTAssertTrue(commands.waitForExistence(timeout: Self.timeout), "Commands ▸")
        commands.hover()
        let claude = commands.menuItems["Claude"]
        XCTAssertTrue(claude.waitForExistence(timeout: Self.timeout), "the command")
        claude.hover()
        pause()
        claude.click()
        // A command runs in the folder shown, as the terminal's title says.
        caption("It opens in your terminal, in this folder", in: scene)
        let terminal = DemoPictures.terminal(
            command: "claude", folder: "/Volumes/Macintosh HD/Users/Home/Projects/Treewise")
        show(
            terminal,
            at: CGPoint(
                x: scene.frame.maxX - terminal.size.width - DemoPictures.terminalInset,
                y: scene.frame.minY + DemoPictures.terminalInset * 2),
            in: scene)
        rest(Self.beat * 4)
        end(scene)
    }
}
