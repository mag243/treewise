import CoreGraphics
import CoreText
import XCTest

/// Proposals that come in after the overview shows its rows (ADR 0163), as the owner met
/// them: a folder with more files than the list shows, whose names all fit its pattern;
/// a change of the pattern makes every file need a name, and each row must show it by
/// itself, without a click, also when the overview opens again:
/// `tools/build.sh uireview proposals`.
extension UIReviewTests {
    /// More files than the overview's list shows at once.
    private static let letterCount = 60
    /// How long every proposal may take to come in, the add-on's service starting included.
    private static let proposalTimeout: TimeInterval = 60
    private static let advanced = "me.m-domain.treewise.file-name-patterns-advanced"
    private static let pattern = "{date:yyyy.MM.dd} {sender} {text}"
    private static let folderID = "uireview-letters"
    private static let folderIDAttribute = "me.m-domain.treewise.folder-id"
    private static let reading = "Reading the file…"
    private static let pageSize = CGSize(width: 595, height: 842)
    private static let fontSize: CGFloat = 14
    private static let lineHeight: CGFloat = 20
    private static let margin: CGFloat = 40
    private static let daysInMonth = 28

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
        press(overview.buttons["Cancel"].firstMatch)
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
        guard !came || !proposed.exists else { return }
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

    /// Made-up letters from Kleine Bakker whose names fit the folder's pattern, and that
    /// pattern in the folder's settings.
    private func writeLetters() throws {
        let root = try XCTUnwrap(root)
        let folder = root.appendingPathComponent("Documents/Letters")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for number in 1...Self.letterCount {
            let month = 1 + (number - 1) / Self.daysInMonth
            let day = 1 + (number - 1) % Self.daysInMonth
            let date = String(format: "2026.%02d.%02d", month, day)
            try Self.writePDF(
                ["Kleine Bakker B.V.", "Advies", String(format: "Datum: %d-%d-2026", day, month)],
                to: folder.appendingPathComponent("\(date) Kleine Bakker Advies \(number).pdf"))
        }
        try seedPattern(for: folder, root: root)
    }

    /// The folder's settings as Treewise keeps them: its id on the folder, and Advanced
    /// File Name Patterns on with the pattern the names fit.
    private func seedPattern(for folder: URL, root: URL) throws {
        let id = Array(Self.folderID.utf8)
        guard setxattr(folder.path, Self.folderIDAttribute, id, id.count, 0, 0) == 0 else {
            throw CocoaError(.fileWriteUnknown)
        }
        let record: [String: Any] = [
            "path": folder.path, "isOnFolder": true,
            "settings": [
                "enabledModules": [Self.advanced], "templates": [Self.advanced: Self.pattern],
            ],
        ]
        let settings = settingsFolder(of: root)
        try FileManager.default.createDirectory(at: settings, withIntermediateDirectories: true)
        try JSONSerialization.data(withJSONObject: [Self.folderID: record])
            .write(to: settings.appendingPathComponent("folder-settings.json"))
    }

    private static func writePDF(_ lines: [String], to url: URL) throws {
        var box = CGRect(origin: .zero, size: pageSize)
        guard let context = CGContext(url as CFURL, mediaBox: &box, nil) else {
            throw CocoaError(.fileWriteUnknown)
        }
        context.beginPDFPage(nil)
        let font = CTFontCreateWithName("Helvetica" as CFString, fontSize, nil)
        for (index, line) in lines.enumerated() {
            let text = NSAttributedString(
                string: line,
                attributes: [
                    NSAttributedString.Key(kCTFontAttributeName as String): font,
                    NSAttributedString.Key(kCTForegroundColorAttributeName as String):
                        CGColor(gray: 0, alpha: 1),
                ])
            context.textPosition = CGPoint(
                x: margin, y: pageSize.height - margin - lineHeight * CGFloat(index + 1))
            CTLineDraw(CTLineCreateWithAttributedString(text), context)
        }
        context.endPDFPage()
        context.closePDF()
    }
}
