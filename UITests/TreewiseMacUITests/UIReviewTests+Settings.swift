import XCTest

/// The UI review's walk through Settings (ADR 0103): `tools/build.sh uireview settings`.
extension UIReviewTests {
    private static let tabs = [
        "General", "Names", "Templates", "Commands", "Add-ons", "Other Apps",
    ]

    /// Starts each paid add-on's trial from its card in Settings, as the user does, and
    /// closes Settings again: the walks that show what an add-on adds need it working. The
    /// notice of one that reads documents' text is answered Keep On, after `notice` saw it
    /// (ADR 0161); how many notices came.
    @MainActor
    @discardableResult
    func startTrials(
        in app: XCUIApplication, notice: ((XCUIElement) -> Void)? = nil
    ) -> Int {
        app.typeKey(",", modifierFlags: .command)
        let window = app.windows[Self.settingsWindow]
        XCTAssertTrue(window.waitForExistence(timeout: Self.timeout), "Settings opens")
        open("Add-ons", in: window)
        let list = window.tables.firstMatch
        XCTAssertTrue(list.groups.firstMatch.waitForExistence(timeout: Self.timeout), "cards show")
        var notices = 0
        for card in cardNames(in: list) {
            // A trial started can take a free card's place before it is reached.
            guard cardNames(in: list).contains(card) else { continue }
            choose(card, in: list)
            let tryIt = window.buttons["Try for 14 Days"]
            if tryIt.exists {
                press(tryIt, in: window.scrollViews.firstMatch)
                if answerContentsNotice(on: window, notice: notice) { notices += 1 }
                settleScreen()
            }
        }
        app.typeKey("w", modifierFlags: .command)
        XCTAssertTrue(window.waitForNonExistence(timeout: Self.timeout), "Settings closes")
        return notices
    }

    /// How long an add-on's notice that it reads documents' text may take to come.
    static let noticeTimeout: TimeInterval = 4

    /// Keeps the add-on on when its trial brought the notice that it reads documents' text
    /// (ADR 0161), after `notice` saw it; whether it came.
    @MainActor
    private func answerContentsNotice(
        on window: XCUIElement, notice: ((XCUIElement) -> Void)?
    ) -> Bool {
        let keepOn = window.sheets.buttons["Keep On"]
        guard keepOn.waitForExistence(timeout: Self.noticeTimeout) else { return false }
        settleScreen()
        notice?(window)
        press(keepOn)
        XCTAssertTrue(keepOn.waitForNonExistence(timeout: Self.timeout), "the notice closes")
        return true
    }

    @MainActor
    func testSettings() throws {
        try eachAppearance(settings)
    }

    /// Every tab of Settings; every add-on card open in turn and back to the first, then
    /// each paid one's trial started from its card; and the Templates tab with the add-on.
    @MainActor
    private func settings(appearance: String?) throws {
        let app = try launch(appearance: appearance)
        app.typeKey(",", modifierFlags: .command)
        let window = app.windows[Self.settingsWindow]
        XCTAssertTrue(window.waitForExistence(timeout: Self.timeout), "Settings opens")
        for tab in Self.tabs {
            open(tab, in: window)
            review(
                window, as: "settings-\(slug(tab))", appearance: appearance, isSettingsPane: true)
        }
        reviewFileViewer(in: window, appearance: appearance)
        reviewCommands(in: window, appearance: appearance)
        try reviewCards(in: window, appearance: appearance, startingTrials: false)
        hoverFirstCard(in: window, appearance: appearance)
        try dragCardsByHeaderOnly(in: window)
        try reviewCards(in: window, appearance: appearance, startingTrials: true)
        checkCardMenu(in: window)
        reviewRecognition(in: window, app: app, appearance: appearance)
        open("Templates", in: window)
        let list = window.tables["templatesList"]
        let year = list.textFields.matching(NSPredicate(format: "value == %@", "Household Year"))
            .firstMatch
        XCTAssertTrue(year.waitForExistence(timeout: Self.timeout), "the templates are listed")
        press(year, in: list)
        let tree = window.outlines["templateTreeEditor"]
        let tax = tree.textFields.matching(NSPredicate(format: "value == %@", "Tax")).firstMatch
        XCTAssertTrue(tax.waitForExistence(timeout: Self.timeout), "its tree shows")
        press(tax, in: tree)
        settleScreen()
        review(
            window, as: "settings-templates-trial", appearance: appearance, isSettingsPane: true)
    }

    /// Settings › Other Apps with Treewise as the file viewer, so its option can be chosen
    /// (ADR 0177), and off again; the run's stand-in takes it, not the Mac's own setting.
    @MainActor
    private func reviewFileViewer(in window: XCUIElement, appearance: String?) {
        let replaces = window.checkBoxes["Show files in Treewise instead of Finder"]
        XCTAssertTrue(replaces.waitForExistence(timeout: Self.timeout), "the switch is there")
        press(replaces)
        settleScreen()
        review(
            window, as: "settings-other-apps-on", appearance: appearance, isSettingsPane: true)
        press(replaces)
    }

    /// Settings › Commands (ADR 0155): first with the command that came through sync, its
    /// dot and what it says under the command; then with two more, the last with a keyword
    /// that is no keyword, so its problem shows under the command.
    @MainActor
    private func reviewCommands(in window: XCUIElement, appearance: String?) {
        open("Commands", in: window)
        XCTAssertTrue(
            window.buttons["Approve"].waitForExistence(timeout: Self.timeout),
            "the command from sync can be approved")
        settleScreen()
        review(
            window, as: "settings-commands-outside", appearance: appearance, isSettingsPane: true)
        for command in ["claude --continue", "zip -r {folder}.zip {selection} {name}"] {
            press(window.buttons["Add Command"])
            let field = window.textFields["Command"]
            press(field)
            field.typeText(command + "\r")
        }
        settleScreen()
        review(
            window, as: "settings-commands-problem", appearance: appearance, isSettingsPane: true)
        // The list of keywords under a brace (ADR 0156), a panel of its own over the pane.
        let field = window.textFields["Command"]
        press(field)
        field.typeKey(.rightArrow, modifierFlags: .command)
        field.typeText(" {")
        let list = XCUIApplication().tables["Keywords"]
        XCTAssertTrue(list.waitForExistence(timeout: Self.timeout), "the keywords are listed")
        settleScreen()
        review(
            window, as: "settings-commands-completion", appearance: appearance,
            also: Self.outsideItsWindow(list, window))
        field.typeKey(.escape, modifierFlags: [])
    }

    /// A panel over a window, as the list of keywords, that reaches past the window's sides,
    /// where it hides what is beside the window and is cut off in its screenshot.
    @MainActor
    static func outsideItsWindow(_ panel: XCUIElement, _ window: XCUIElement)
        -> [UIReviewFinding]
    {
        let (inner, outer) = (panel.frame, window.frame)
        guard inner.minX < outer.minX || inner.maxX > outer.maxX else { return [] }
        return [
            UIReviewFinding(
                check: "panelOutsideWindow", element: "table \"Keywords\"",
                detail: "\(inner) reaches past the window \(outer)")
        ]
    }

    /// Opens each card of the Add-ons tab in turn, and the first again after the last.
    /// `startingTrials` starts each paid add-on's trial from its card, as the user does.
    @MainActor
    private func reviewCards(in window: XCUIElement, appearance: String?, startingTrials: Bool)
        throws
    {
        open("Add-ons", in: window)
        // Each card is a group named after its add-on.
        let list = window.tables.firstMatch
        XCTAssertTrue(list.groups.firstMatch.waitForExistence(timeout: Self.timeout), "cards show")
        let name = startingTrials ? "settings-add-ons-trial" : "settings-add-ons"
        for card in cardNames(in: list) {
            // A trial started can take a free card's place before it is reached.
            guard cardNames(in: list).contains(card) else { continue }
            choose(card, in: list)
            let tryIt = window.buttons["Try for 14 Days"]
            if startingTrials, tryIt.exists {
                press(tryIt, in: window.scrollViews.firstMatch)
                // The add-on that reads documents' text says so once (ADR 0161).
                _ = answerContentsNotice(on: window, notice: nil)
                settleScreen()
            }
            review(
                window, as: "\(name)-\(slug(card))", appearance: appearance,
                isSettingsPane: true)
        }
        // Back to the first card there is now: a trial can take a free card's place.
        if let first = cardNames(in: list).first {
            choose(first, in: list)
            review(
                window, as: "\(name)-\(slug(first))-again", appearance: appearance,
                isSettingsPane: true)
        }
    }

    /// The cards of the list, each a group named after its add-on.
    @MainActor
    func cardNames(in list: XCUIElement) -> [String] {
        // A card's title is a text in it with the card's own name; a long label, as the
        // fields a card recognizes, is matched by value, as a query cannot take it.
        list.groups.allElementsBoundByIndex.filter { group in
            !group.label.isEmpty
                && group.staticTexts.matching(NSPredicate(format: "value == %@", group.label))
                    .firstMatch.exists
        }.map(\.label)
    }

    @MainActor
    func choose(_ card: String, in list: XCUIElement) {
        // The first, so a card shown twice is left to the checks to find, not the walk.
        let title = list.groups[card].firstMatch.staticTexts[card].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: Self.timeout), "\(card) shows")
        press(title, in: list)
        settleScreen()
    }

    /// A right-click on a paid card offers what the card allows (ADR 0105): its order, and
    /// Turn Off, as File Name Patterns, which it replaces, proposes names without it
    /// (ADR 0161).
    @MainActor
    private func checkCardMenu(in window: XCUIElement) {
        let list = window.tables.firstMatch
        guard let card = cardNames(in: list).first(where: { $0.hasPrefix("Advanced") }) else {
            return
        }
        press(list.groups[card].firstMatch.staticTexts[card].firstMatch, in: list, .rightClick)
        let menu = list.menus.firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: Self.timeout), "the card has a menu")
        XCTAssertTrue(menu.menuItems["Move Up"].exists, "the card's menu offers its order")
        XCTAssertTrue(menu.menuItems["Turn Off"].exists, "and Turn Off, as its switch does")
        window.typeKey(.escape, modifierFlags: [])
    }

    /// The pointer on the first card, whose icon then shows the grip (ADR 0106).
    @MainActor
    private func hoverFirstCard(in window: XCUIElement, appearance: String?) {
        let list = window.tables.firstMatch
        guard let card = cardNames(in: list).first else { return }
        press(list.groups[card].firstMatch.staticTexts[card].firstMatch, in: list, .hover)
        settleScreen()
        review(
            window, as: "settings-add-ons-hover", appearance: appearance, isSettingsPane: true)
    }

    /// A card is taken by its header only (ADR 0106): a drag from an open card's body leaves
    /// the order alone, one from its title moves it.
    @MainActor
    private func dragCardsByHeaderOnly(in window: XCUIElement) throws {
        let list = window.tables.firstMatch
        let names = cardNames(in: list)
        guard names.count >= 2, let last = names.last(where: { $0.hasPrefix("Advanced") }),
            let first = names.first, first != last
        else { return }
        choose(last, in: list)
        let card = list.groups[last].firstMatch
        // A text in the body that is not selectable, as its summary is, so a drag there is
        // the list's to start or not.
        let body = card.staticTexts.matching(NSPredicate(format: "value == 'Recognizes'"))
            .firstMatch
        let target = list.groups[first].firstMatch.staticTexts[first].firstMatch
        XCTAssertTrue(body.waitForExistence(timeout: Self.timeout), "the card is open")
        drag(body, onto: target)
        XCTAssertEqual(cardNames(in: list).first, first, "a drag from the body moves nothing")
        drag(card.staticTexts[last].firstMatch, onto: target)
        XCTAssertTrue(
            XCUIApplication().eventually { cardNames(in: list).first == last },
            "a drag from the title moves the card")
    }

    @MainActor
    private func drag(_ source: XCUIElement, onto target: XCUIElement) {
        let centre = CGVector(dx: 0.5, dy: 0.5)
        source.coordinate(withNormalizedOffset: centre).click(
            forDuration: 0.5, thenDragTo: target.coordinate(withNormalizedOffset: centre),
            withVelocity: .slow, thenHoldForDuration: 0.3)
        settleScreen()
    }
}
