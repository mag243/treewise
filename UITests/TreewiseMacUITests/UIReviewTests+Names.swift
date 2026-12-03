import XCTest

/// The UI review's walk through proposed names (ADR 0103): `tools/build.sh uireview
/// names`. The overview of a folder's names, with its add-ons header open, an add-on's
/// pattern being changed with the list of its fields, and a paid add-on's pattern editor
/// with a button for each of its fields.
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
            also: headingsWithoutContent(["In This Folder"], in: overview))
        let header = overview.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Add-ons:'"))
            .firstMatch
        if header.waitForExistence(timeout: Self.timeout) {
            press(header)
            settleScreen()
            review(overview, as: "names-add-ons", appearance: appearance)
        }
        reviewPatternCompletion(in: overview, appearance: appearance)
        press(overview.buttons["Cancel"].firstMatch)
        XCTAssertTrue(overview.waitForNonExistence(timeout: Self.timeout), "the overview closes")
        startTrials(in: app)
        reviewPaidPatternEditor(in: app, appearance: appearance)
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
        let change = overview.links["Change"].firstMatch
        guard change.waitForExistence(timeout: Self.timeout) else {
            return XCTFail("the paid add-on's pattern can be changed")
        }
        press(change)
        XCTAssertTrue(overview.buttons["{sender}"].waitForExistence(timeout: Self.timeout))
        settleScreen()
        review(overview, as: "names-pattern-editor", appearance: appearance)
    }

    /// An add-on's pattern being changed, with the list of its fields under a brace
    /// (ADR 0156).
    @MainActor
    private func reviewPatternCompletion(in overview: XCUIElement, appearance: String?) {
        let change = overview.links["Change"].firstMatch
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
