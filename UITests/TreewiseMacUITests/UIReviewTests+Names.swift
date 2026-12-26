import XCTest

/// The UI review's walk through proposed names (ADR 0103): `tools/build.sh uireview
/// names`. The overview of a folder's names, with its add-ons header open, an add-on's
/// pattern being changed with the list of its fields, a paid add-on's pattern editor
/// with a button for each of its fields, and the notice that an add-on reads documents'
/// text (ADR 0161), as its trial starts in Settings and in the overview. A name with stray
/// spaces shows a repair's bandage and Approve Repairs, and a pattern whose two text fields
/// run together shows a hint (ADR 0170). `testNameRows` belongs to this category too.
extension UIReviewTests {
    @MainActor
    func testNames() throws {
        try eachAppearance(names)
    }

    @MainActor
    private func names(appearance: String?) throws {
        let app = try launch(appearance: appearance)
        app.go(to: "Documents/Taxes", timeout: Self.timeout)
        XCTAssertTrue(
            app.tables.staticTexts["Payment reminder.pdf"].waitForExistence(timeout: Self.timeout))
        let file = app.menuBarItems["File"]
        press(file)
        press(file.menuItems["Suggest Names…"])
        let overview = app.windows.matching(NSPredicate(format: "title BEGINSWITH 'Suggest Names'"))
            .firstMatch
        XCTAssertTrue(overview.waitForExistence(timeout: Self.timeout), "the overview opens")
        settleScreen()
        review(
            overview, as: "names-overview", appearance: appearance,
            also: headingsWithoutContent(["In This Folder"], in: overview)
                + bandsBelowTheLastRow(of: overview.outlines.firstMatch, in: overview))
        XCTAssertTrue(
            overview.descendants(matching: .any)["repairMark"].firstMatch.waitForExistence(
                timeout: Self.timeout), "a name with stray spaces shows a repair's bandage")
        XCTAssertTrue(
            overview.buttons["approveRepairs"].waitForExistence(timeout: Self.timeout),
            "a repair shows Approve Repairs")
        reviewPatternCompletion(in: overview, appearance: appearance)
        press(overview.buttons["Cancel"].firstMatch)
        XCTAssertTrue(overview.waitForNonExistence(timeout: Self.timeout), "the overview closes")
        let notices = startTrials(in: app) { settings in
            self.review(settings, as: "names-contents-notice-settings", appearance: appearance)
        }
        XCTAssertEqual(notices, 1, "the add-on that reads contents says so as its trial starts")
        reviewPaidPatternEditor(in: app, appearance: appearance)
        app.terminate()
        try reviewContentsNoticeInOverview(appearance: appearance)
    }

    /// The notice on the overview, as its trial starts there: before the overview reads
    /// with the add-on; Turn Off leaves the proposals to File Name Patterns.
    @MainActor
    private func reviewContentsNoticeInOverview(appearance: String?) throws {
        let app = try launch(appearance: appearance)
        app.go(to: "Documents/Taxes", timeout: Self.timeout)
        let file = app.menuBarItems["File"]
        press(file)
        press(file.menuItems["Suggest Names…"])
        let overview = app.windows.matching(NSPredicate(format: "title BEGINSWITH 'Suggest Names'"))
            .firstMatch
        XCTAssertTrue(overview.waitForExistence(timeout: Self.timeout), "the overview opens")
        let tryIt = overview.links["Try Advanced File Name Patterns"].firstMatch
        guard tryIt.waitForExistence(timeout: Self.timeout) else {
            return XCTFail("the overview offers the paid add-on's trial")
        }
        press(tryIt)
        let turnOff = overview.sheets.buttons["Turn Off"]
        guard turnOff.waitForExistence(timeout: Self.timeout) else {
            return XCTFail("the notice comes as the trial starts")
        }
        settleScreen()
        review(overview, as: "names-contents-notice", appearance: appearance)
        press(turnOff)
        XCTAssertTrue(
            overview.sheets.firstMatch.waitForNonExistence(timeout: Self.timeout),
            "the notice closes")
        settleScreen()
        review(overview, as: "names-after-turn-off", appearance: appearance)
        XCTAssertTrue(
            overview.buttons["patternEdit"].firstMatch.waitForExistence(timeout: Self.timeout),
            "the standard add-on's pattern makes the proposals")
        press(overview.buttons["Cancel"].firstMatch)
        XCTAssertTrue(overview.waitForNonExistence(timeout: Self.timeout), "the overview closes")
        turnOnAgain("Advanced File Name Patterns", in: app, appearance: appearance)
    }

    /// Turns an add-on that Turn Off turned off on again with its switch in Settings ›
    /// Add-ons, and sees the overview use it again, without the notice (ADR 0161).
    @MainActor
    private func turnOnAgain(_ addOn: String, in app: XCUIApplication, appearance: String?) {
        app.typeKey(",", modifierFlags: .command)
        let settings = app.windows[Self.settingsWindow]
        XCTAssertTrue(settings.waitForExistence(timeout: Self.timeout), "Settings opens")
        open("Add-ons", in: settings)
        let toggle = settings.switches[addOn].firstMatch
        guard toggle.waitForExistence(timeout: Self.timeout) else {
            return XCTFail("Settings has the switch of \(addOn)")
        }
        XCTAssertFalse(Self.isOn(toggle), "Turn Off turned \(addOn) off in Settings too")
        // The card may stand partly below the list's edge.
        press(toggle, in: settings.scrollViews.containing(.table, identifier: nil).firstMatch)
        XCTAssertTrue(Self.isOn(toggle), "\(addOn) is on again")
        settleScreen()
        XCTAssertTrue(
            settings.switches[addOn].firstMatch.waitForExistence(timeout: Self.timeout),
            "\(addOn), on, keeps its switch, so Settings can turn it off too")
        XCTAssertFalse(
            settings.sheets.firstMatch.waitForExistence(timeout: Self.noticeTimeout),
            "the notice does not come back")
        settleScreen()
        review(settings, as: "names-turned-on-again-settings", appearance: appearance)
        app.typeKey("w", modifierFlags: .command)
        XCTAssertTrue(settings.waitForNonExistence(timeout: Self.timeout), "Settings closes")
        let file = app.menuBarItems["File"]
        press(file)
        press(file.menuItems["Suggest Names…"])
        let overview = app.windows.matching(NSPredicate(format: "title BEGINSWITH 'Suggest Names'"))
            .firstMatch
        XCTAssertTrue(overview.waitForExistence(timeout: Self.timeout), "the overview opens")
        XCTAssertTrue(
            overview.buttons["patternEdit"].firstMatch.waitForExistence(timeout: Self.timeout),
            "a pattern makes the proposals again")
        XCTAssertFalse(
            overview.links["Try \(addOn)"].exists, "\(addOn) is there, so it is not offered")
        XCTAssertFalse(overview.sheets.firstMatch.exists, "the notice does not come back")
        settleScreen()
        review(overview, as: "names-turned-on-again", appearance: appearance)
    }

    /// Whether a switch is on, as XCUITest gives its value as a number or as text.
    @MainActor
    private static func isOn(_ toggle: XCUIElement) -> Bool {
        if let number = toggle.value as? NSNumber { return number.boolValue }
        return (toggle.value as? String) == "1"
    }

    /// The pattern editor of the add-on that makes names once every trial runs: Advanced
    /// File Name Patterns, whose fields include those it reads from contents.
    @MainActor
    private func reviewPaidPatternEditor(in app: XCUIApplication, appearance: String?) {
        let file = app.menuBarItems["File"]
        press(file)
        press(file.menuItems["Suggest Names…"])
        let overview = app.windows.matching(NSPredicate(format: "title BEGINSWITH 'Suggest Names'"))
            .firstMatch
        XCTAssertTrue(overview.waitForExistence(timeout: Self.timeout), "the overview opens")
        let change = overview.buttons["patternEdit"].firstMatch
        guard change.waitForExistence(timeout: Self.timeout) else {
            return XCTFail("the paid add-on's pattern can be changed")
        }
        XCTAssertFalse(overview.sheets.firstMatch.exists, "the notice came once, in Settings")
        press(change)
        XCTAssertTrue(overview.menuButtons["Insert Field"].waitForExistence(timeout: Self.timeout))
        settleScreen()
        review(overview, as: "names-pattern-editor", appearance: appearance)
        reviewPatternHint(in: overview, appearance: appearance)
    }

    /// The hint under a pattern whose sender and rest only a space parts, which no repair
    /// can tell apart (ADR 0170); the pattern is put back afterwards.
    @MainActor
    private func reviewPatternHint(in overview: XCUIElement, appearance: String?) {
        let field = overview.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: Self.timeout))
        let original = field.value as? String ?? ""
        press(field)
        field.typeKey("a", modifierFlags: .command)
        field.typeText("{date:yyyy.MM.dd} {sender} {text}")
        XCTAssertTrue(
            overview.staticTexts["patternHint"].waitForExistence(timeout: Self.timeout),
            "two text fields run together show a hint")
        settleScreen()
        review(overview, as: "names-pattern-hint", appearance: appearance)
        field.typeKey("a", modifierFlags: .command)
        // Longer than the window is wide: it goes on the next line, whole.
        let height = field.frame.height
        field.typeText(
            "{date:yyyy.MM.dd} {sender} - {kind} {number} - {subject}[ - {text}] <signed|draft|final> for the archive of the association"
        )
        XCTAssertTrue(
            XCUIApplication().eventually { field.frame.height > height },
            "the field grows with a long pattern")
        settleScreen()
        review(overview, as: "names-pattern-long", appearance: appearance)
        press(overview.buttons["patternDone"])
        settleScreen()
        review(overview, as: "names-pattern-long-shown", appearance: appearance)
        press(overview.buttons["patternEdit"])
        field.typeKey("a", modifierFlags: .command)
        field.typeText(original)
    }

    /// An add-on's pattern being changed, with the list of its fields under a brace
    /// (ADR 0156).
    @MainActor
    private func reviewPatternCompletion(in overview: XCUIElement, appearance: String?) {
        let change = overview.buttons["patternEdit"].firstMatch
        guard change.waitForExistence(timeout: Self.timeout) else {
            return XCTFail("the add-on's pattern can be changed")
        }
        press(change)
        let field = overview.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: Self.timeout))
        press(field)
        field.typeKey(.rightArrow, modifierFlags: .command)
        field.typeText(" {")
        let list = XCUIApplication().tables["Keywords"]
        XCTAssertTrue(list.waitForExistence(timeout: Self.timeout), "the fields are listed")
        settleScreen()
        review(
            overview, as: "names-pattern-completion", appearance: appearance,
            also: Self.outsideItsWindow(list, overview))
        // The forms of a period, with what each gives (ADR 0207).
        field.typeText("month:")
        settleScreen()
        review(
            overview, as: "names-pattern-period", appearance: appearance,
            also: Self.outsideItsWindow(list, overview))
        field.typeText("0}")
        settleScreen()
        review(overview, as: "names-pattern-period-problem", appearance: appearance)
        field.typeKey(.escape, modifierFlags: [])
    }

    /// How far below a heading the first of what it heads may start.
    private static let underHeading: CGFloat = 30

    /// A finding for each of `headings` that shows with nothing under it: a heading over an
    /// empty section.
    @MainActor
    func headingsWithoutContent(_ headings: [String], in window: XCUIElement)
        -> [UIReviewFinding]
    {
        let texts = window.staticTexts.allElementsBoundByIndex
        return headings.compactMap { heading in
            guard let title = texts.first(where: { ($0.value as? String) == heading }) else {
                return nil
            }
            let below = texts.contains { text in
                text.frame.minY >= title.frame.maxY
                    && text.frame.minY - title.frame.maxY < Self.underHeading
                    && text.frame.minX < title.frame.maxX && text.frame.maxX > title.frame.minX
            }
            return below
                ? nil
                : UIReviewFinding(
                    check: "emptySection", element: "text \"\(heading)\"",
                    detail: "a heading with nothing under it")
        }
    }
}
