import XCTest

/// Proposals that come in after the overview shows its rows (ADR 0163), as the owner met
/// them: a folder with more files than the list shows, whose names all fit its pattern;
/// a change of the pattern makes every file need a name, and each row must show it by
/// itself, without a click, also when the overview opens again:
/// `tools/build.sh uireview proposals`.
extension UIReviewTests {
    /// More files than the overview's list shows at once.
    private static let letterCount = 60
    /// How many letters there are of each kind.
    private static let perKind = letterCount / UIReviewLetters.kinds.count
    /// How long every proposal may take to come in: the add-on's service starts, and the
    /// model that reads a logo loads first, which test runs do not warm.
    private static let proposalTimeout: TimeInterval = 120
    private static let advanced = "me.m-domain.treewise.file-name-patterns-advanced"
    private static let pattern = "{date:yyyy.MM.dd} {sender} {text}"
    private static let folderID = "uireview-letters"
    private static let folderIDAttribute = "me.m-domain.treewise.folder-id"
    private static let reading = "Reading the file…"

    @MainActor
    func testProposals() throws {
        try writeLetters()
        let app = try launch(appearance: nil)
        startTrials(in: app)
        app.go(to: "Documents/Letters", timeout: Self.timeout)
        let overview = openOverview(in: app)
        // Every name fits; an `a` in front of the pattern makes every file need a name.
        let change = overview.links["Change"].firstMatch
        XCTAssertTrue(change.waitForExistence(timeout: Self.timeout), "the pattern can change")
        press(change)
        let field = overview.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: Self.timeout))
        press(field)
        field.typeKey(.leftArrow, modifierFlags: .command)
        field.typeText("a")
        field.typeKey(.return, modifierFlags: [])
        expectProposalsWithoutAClick(in: overview, as: "proposals-after-the-change")
        review(overview, as: "proposals-after-the-change", appearance: nil)
        // Cancel would keep nothing of the changed pattern (ADR 0176).
        press(overview.buttons["Save for This Folder"].firstMatch)
        XCTAssertTrue(overview.waitForNonExistence(timeout: Self.timeout))
        expectProposalsWithoutAClick(in: openOverview(in: app), as: "proposals-opened-again")
        app.terminate()
    }

    /// Waits, without a click, until no row on screen says it is still reading, and then
    /// for the proposals on screen; on a failure it keeps the rows, and the rows after a
    /// click, to show whether they were there and only not drawn.
    @MainActor
    private func expectProposalsWithoutAClick(in overview: XCUIElement, as name: String) {
        let list = overview.outlines.firstMatch
        let reading = list.staticTexts.matching(NSPredicate(format: "value == %@", Self.reading))
            .firstMatch
        let came = reading.waitForNonExistence(timeout: Self.proposalTimeout)
        let proposed = list.staticTexts.matching(NSPredicate(format: "value BEGINSWITH 'a2026'"))
            .firstMatch
        XCTAssertTrue(came, "\(name): no row on screen keeps \"Reading the file…\"")
        XCTAssertTrue(proposed.exists, "\(name): the rows on screen show their proposals")
        // Each letter whose sender is only in its logo, or shortened in a mail address,
        // shows the logo's sender, read late, by itself.
        let fromLogos = ["a2026* Gemeente Broekhoven Advies*", "a2026* Natuur en Co Rapport*"]
        let logosCame = fromLogos.allSatisfy { pattern in
            let rows = list.staticTexts.matching(
                NSPredicate(format: "value LIKE %@ AND NOT (value CONTAINS %@)", pattern, "▮"))
            let all = XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "count == %d", Self.perKind), object: rows)
            return XCTWaiter().wait(for: [all], timeout: Self.proposalTimeout) == .completed
        }
        XCTAssertTrue(logosCame, "\(name): every letter shows its logo's sender")
        guard !came || !proposed.exists || !logosCame else { return }
        keep(overview, as: name)
        press(list.cells.element(boundBy: 1))
        settleScreen()
        keep(overview, as: name + "-after-a-click")
    }

    @MainActor
    private func keep(_ overview: XCUIElement, as name: String) {
        let screenshot = XCTAttachment(screenshot: overview.screenshot())
        screenshot.name = name
        screenshot.lifetime = .keepAlways
        add(screenshot)
        let texts = overview.outlines.firstMatch.staticTexts.allElementsBoundByIndex
            .compactMap { $0.value as? String }.filter { !$0.isEmpty }
        let rows = XCTAttachment(string: texts.joined(separator: "\n"))
        rows.name = name + "-rows"
        rows.lifetime = .keepAlways
        add(rows)
    }

    @MainActor
    private func openOverview(in app: XCUIApplication) -> XCUIElement {
        let file = app.menuBarItems["File"]
        press(file)
        press(file.menuItems["Suggest Names…"])
        let overview = app.windows.matching(
            NSPredicate(format: "title BEGINSWITH 'Suggest Names'")
        ).firstMatch
        XCTAssertTrue(overview.waitForExistence(timeout: Self.timeout), "the overview opens")
        return overview
    }

    /// Made-up letters of each kind, whose names fit the folder's pattern, and that
    /// pattern in the folder's settings.
    private func writeLetters() throws {
        let root = try XCTUnwrap(root)
        let folder = root.appendingPathComponent("Documents/Letters")
        try UIReviewLetters.write(Self.letterCount, to: folder)
        try seedPattern(
            Self.pattern, module: Self.advanced, for: folder, id: Self.folderID, root: root)
    }

    /// The folder's settings as Treewise keeps them: `id` on the folder, and `module` on
    /// with the pattern the names fit, beside the settings other folders have.
    func seedPattern(
        _ pattern: String, module: String, for folder: URL, id folderID: String, root: URL
    ) throws {
        let id = Array(folderID.utf8)
        guard setxattr(folder.path, Self.folderIDAttribute, id, id.count, 0, 0) == 0 else {
            throw CocoaError(.fileWriteUnknown)
        }
        let record: [String: Any] = [
            "path": folder.path, "isOnFolder": true,
            "settings": [
                "enabledModules": [module], "templates": [module: pattern],
            ],
        ]
        let settings = settingsFolder(of: root)
        try FileManager.default.createDirectory(at: settings, withIntermediateDirectories: true)
        let file = settings.appendingPathComponent("folder-settings.json")
        var records =
            (try? Data(contentsOf: file)).flatMap {
                try? JSONSerialization.jsonObject(with: $0) as? [String: Any]
            } ?? [:]
        records[folderID] = record
        try JSONSerialization.data(withJSONObject: records).write(to: file)
    }
}
