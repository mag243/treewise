import XCTest

/// The overview's rows of long names as the list scrolls (ADR 0103): names that run onto a
/// next line, below them the group of names that already fit, scrolled down past it and
/// back up. Each row must hold its names whole, without running over the next, and the
/// list must keep its height, so it does not jump as rows come into sight. Part of the
/// `names` category: `tools/build.sh uireview names`, or alone `uireview testNameRows`.
extension UIReviewTests {
    /// The most turns of the wheel towards a row: enough to pass every row of long names.
    private static let mostWheelTurns = 60
    /// How far one turn of the wheel moves the list.
    private static let wheelTurn: CGFloat = 120
    /// How far from the list's edge the wheel turns.
    private static let wheelInset: CGFloat = 30
    /// The least part of the wheel's turns the list must have moved by.
    private static let leastProgress: CGFloat = 0.5

    @MainActor
    func testNameRows() throws {
        try eachAppearance(reviewScrolledNameRows)
    }

    /// Files whose names fit the folder's pattern, and as many that do not: more rows than
    /// the overview shows at once.
    private static let longNameCount = 24
    private static let longNamesPattern = "{date:yyyy-MM-dd} {text}"
    private static let longNamesFolderID = "uireview-long-names"
    /// A name as long as a sender, a number, a subject and an address make it, which runs
    /// onto a next line at the overview's width.
    private static let longText =
        "Acme Kabel en Sloop - JK-o-26049 - Offerte sloop en asbestverwijdering - Dorpsstraat 1"
        + " Zandrug"

    /// What a scroll towards a row found on the way.
    private struct Scrolled {
        var heights: [CGFloat] = []
        var findings: [UIReviewFinding] = []
        var reached = true
    }

    /// Writes the files and the folder's pattern, opens the overview, and reviews it opened,
    /// scrolled down past the group of names that fit, and scrolled back up.
    @MainActor
    private func reviewScrolledNameRows(appearance: String?) throws {
        try writeLongNames()
        let app = try launch(appearance: appearance)
        app.go(to: "Documents/Reports", timeout: Self.timeout)
        let file = app.menuBarItems["File"]
        press(file)
        press(file.menuItems["Suggest Names…"])
        let overview = app.windows.matching(NSPredicate(format: "title BEGINSWITH 'Suggest Names'"))
            .firstMatch
        XCTAssertTrue(overview.waitForExistence(timeout: Self.timeout), "the overview opens")
        let list = overview.outlines.firstMatch
        let group = list.buttons.matching(NSPredicate(format: "label CONTAINS 'already fit'"))
            .firstMatch
        XCTAssertTrue(group.waitForExistence(timeout: Self.timeout), "the names that fit group")
        settleScreen()
        review(overview, as: "name-rows-opened", appearance: appearance)
        // The group opening makes the list taller; before and after, it keeps one height.
        var wheelDown: CGFloat?
        let closed = scrollSteadily(to: group, in: list, of: overview, wheelDown: &wheelDown)
        var found = closed.findings + heightChanges(closed.heights, "with the group closed")
        if closed.reached {
            found += reviewFittingRows(
                of: group, in: list, of: overview, appearance: appearance, wheelDown: &wheelDown)
        }
        settleScreen()
        review(overview, as: "name-rows-scrolled", appearance: appearance, also: found)
        press(overview.buttons["Cancel"].firstMatch)
        app.terminate()
    }

    /// Opens the group of names that fit, scrolls to its last row, reviews that, and
    /// scrolls back to the first row; gives what the scrolling found.
    @MainActor
    private func reviewFittingRows(
        of group: XCUIElement, in list: XCUIElement, of overview: XCUIElement, appearance: String?,
        wheelDown: inout CGFloat?
    ) -> [UIReviewFinding] {
        let closedWidth = list.frame.width
        if !Self.text(Self.fittingName(0), in: list).exists { press(group) }
        let last = Self.text(Self.fittingName(Self.longNameCount - 1), in: list)
        XCTAssertTrue(last.waitForExistence(timeout: Self.timeout), "the names that fit show")
        settleScreen()
        let down = scrollSteadily(to: last, in: list, of: overview, wheelDown: &wheelDown)
        settleScreen()
        review(overview, as: "name-rows-scrolled-down", appearance: appearance)
        let first = Self.text(Self.otherName(0), in: list)
        let up = scrollSteadily(to: first, in: list, of: overview, wheelDown: &wheelDown)
        return down.findings + up.findings + widened(list, from: closedWidth)
            + heightChanges(down.heights + up.heights, "with the group open")
    }

    /// The list wider with the group open than it was closed: it filled what shows of it, so
    /// its rows then run from edge to edge, without the margins and round corners of an
    /// inset list, and their ends are out of sight.
    @MainActor
    private func widened(_ list: XCUIElement, from closed: CGFloat) -> [UIReviewFinding] {
        guard list.frame.width > closed + 1 else { return [] }
        return [
            UIReviewFinding(
                check: "listWiderThanShown", element: "outline",
                detail: "\(list.frame.width) wide with the group open, \(closed) closed")
        ]
    }

    /// Turns the wheel over `list` until `element` shows whole, always the same way. Which
    /// way the wheel moves the list down follows the system's setting: `wheelDown` keeps it,
    /// found from how the list moves for the first turn, at its top. The review's own
    /// scrolling turns back where the element moves off, which a list whose rows change
    /// height as they come into sight does while it scrolls towards it. Gives the heights
    /// the list had on the way, and a finding where the list did not follow the wheel.
    @MainActor
    private func scrollSteadily(
        to element: XCUIElement, in list: XCUIElement, of overview: XCUIElement,
        wheelDown: inout CGFloat?
    ) -> Scrolled {
        var scrolled = Scrolled(heights: [list.frame.height])
        guard !shownPart(of: list).contains(element.frame) else { return scrolled }
        let point = wheelPoint(over: list, of: overview)
        let down = element.frame.midY > shownPart(of: list).midY
        let start = list.frame.minY
        var turns: CGFloat = 0
        if wheelDown == nil {
            point.scroll(byDeltaX: 0, deltaY: -Self.wheelTurn)
            turns += 1
            // Scrolled down, the list's top goes up.
            wheelDown = list.frame.minY < start ? -Self.wheelTurn : Self.wheelTurn
        }
        let step = (wheelDown ?? -Self.wheelTurn) * (down ? 1 : -1)
        while Int(turns) < Self.mostWheelTurns, !shownPart(of: list).contains(element.frame) {
            point.scroll(byDeltaX: 0, deltaY: step)
            turns += 1
            scrolled.heights.append(list.frame.height)
        }
        scrolled.reached = shownPart(of: list).contains(element.frame)
        let moved = abs(list.frame.minY - start)
        if !scrolled.reached, moved < turns * Self.wheelTurn * Self.leastProgress {
            scrolled.findings.append(
                UIReviewFinding(
                    check: "scrollHeldBack", element: "outline",
                    detail:
                        "moved \(moved) for \(Int(turns)) turns of the wheel of \(Self.wheelTurn)"
                ))
        }
        return scrolled
    }

    /// Where the wheel turns over `list`: in the part that shows, near its end away from the
    /// selected row, whose name field would scroll its own text.
    @MainActor
    private func wheelPoint(over list: XCUIElement, of overview: XCUIElement) -> XCUICoordinate {
        let shown = shownPart(of: list)
        let selected = list.cells.matching(NSPredicate(format: "selected == YES")).firstMatch
        let selectedY = selected.exists ? selected.frame.midY : shown.minY
        let y = selectedY < shown.midY ? shown.maxY - Self.wheelInset : shown.minY + Self.wheelInset
        let window = overview.frame
        return overview.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: shown.midX - window.minX, dy: y - window.minY))
    }

    /// The list taller or shorter on the way than it was: its rows' heights were guesses
    /// until they came into sight.
    private func heightChanges(_ heights: [CGFloat], _ when: String) -> [UIReviewFinding] {
        guard let least = heights.min(), let most = heights.max(), most - least > 1 else {
            return []
        }
        return [
            UIReviewFinding(
                check: "listHeightChanged", element: "outline",
                detail: "between \(least) and \(most) tall while it scrolled \(when)")
        ]
    }

    /// What shows of `list`: the scroll view around it. Found by what it holds, not by its
    /// index among the window's scroll views, which changes while the list lays out its rows.
    @MainActor
    private func shownPart(of list: XCUIElement) -> CGRect {
        let around = XCUIApplication().scrollViews.containing(.outline, identifier: nil).firstMatch
        return around.exists ? around.frame.intersection(list.frame) : list.frame
    }

    /// A text by its value: a name longer than a query by identifier takes.
    @MainActor
    private static func text(_ value: String, in list: XCUIElement) -> XCUIElement {
        list.staticTexts.matching(NSPredicate(format: "value == %@", value)).firstMatch
    }

    private static func fittingName(_ index: Int) -> String {
        String(format: "2026-03-%02d %@ %d.pdf", index % 28 + 1, longText, index)
    }

    private static func otherName(_ index: Int) -> String {
        "\(longText), part \(index).pdf"
    }

    private func writeLongNames() throws {
        let root = try XCTUnwrap(root)
        let folder = root.appendingPathComponent("Documents/Reports")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for index in 0..<Self.longNameCount {
            for name in [Self.fittingName(index), Self.otherName(index)] {
                try Data("invented".utf8).write(to: folder.appendingPathComponent(name))
            }
        }
        try seedPattern(
            Self.longNamesPattern, module: "me.m-domain.treewise.file-name-patterns",
            for: folder, id: Self.longNamesFolderID, root: root)
    }
}
