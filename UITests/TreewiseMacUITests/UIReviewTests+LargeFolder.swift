import XCTest

/// How Suggest Names does on a folder of hundreds of documents (ADR 0171, ADR 0172): how
/// long until its rows show, how long until every document is read, and how long a turn
/// of the wheel takes while it reads and after. It measures and sets no limit but that
/// the reading ends; the times are in the log, each on a line with `LARGE FOLDER`. Part of
/// the `names` category: `tools/build.sh uireview names`, or alone
/// `uireview testLargeFolder`.
extension UIReviewTests {
    /// The files whose names do not fit the pattern, which get a row each.
    private static let largeRowCount = 300
    /// The files whose names fit, read only for the senders' spellings.
    private static let largeFittingCount = 100
    private static let largePattern = "{date:yyyy.MM.dd} {sender} - {text}"
    private static let largeModule = "me.m-domain.treewise.file-name-patterns-advanced"
    private static let largeFolderID = "uireview-large-folder"
    /// How long reading every document may take before the test gives up.
    private static let largeReadingTimeout: TimeInterval = 1200
    /// How often the count of what is still read is noted.
    private static let largeNoteEvery: TimeInterval = 15
    private static let largeWheelTurns = 15
    private static let largeWheelTurn: CGFloat = 120
    private static let daysInMonth = 28
    private static let monthsInYear = 12
    /// The senders the fitting names write, in the order of `UIReviewLetters.kinds`.
    private static let largeSenders = [
        "Kleine Bakker", "Belastingdienst", "Groene Advies", "Gemeente Broekhoven",
        "Natuur en Co", "Notities",
    ]

    @MainActor
    func testLargeFolder() throws {
        try writeLargeFolder()
        let app = try launch(appearance: nil)
        startTrials(in: app)
        app.go(to: "Documents/Archive", timeout: Self.timeout)
        let file = app.menuBarItems["File"]
        press(file)
        let asked = Date()
        press(file.menuItems["Suggest Names…"])
        let overview = app.windows.matching(NSPredicate(format: "title BEGINSWITH 'Suggest Names'"))
            .firstMatch
        XCTAssertTrue(overview.waitForExistence(timeout: Self.timeout), "the overview opens")
        let list = overview.outlines.firstMatch
        XCTAssertTrue(
            list.cells.firstMatch.waitForExistence(timeout: Self.largeReadingTimeout),
            "the rows show")
        note("rows shown after", Date().timeIntervalSince(asked))
        note("a turn of the wheel while reading", wheelTime(over: list, of: overview))
        let reading = overview.staticTexts.matching(
            NSPredicate(format: "value BEGINSWITH 'Reading ' AND value ENDSWITH 'files…'")
        ).firstMatch
        while reading.exists, Date().timeIntervalSince(asked) < Self.largeReadingTimeout {
            let left = reading.value as? String ?? ""
            note("still \"\(left)\" after", Date().timeIntervalSince(asked))
            Thread.sleep(forTimeInterval: Self.largeNoteEvery)
        }
        XCTAssertFalse(reading.exists, "every document is read")
        note("every document read after", Date().timeIntervalSince(asked))
        note("a turn of the wheel after reading", wheelTime(over: list, of: overview))
        settleScreen()
        review(overview, as: "large-folder-read", appearance: nil)
        press(overview.buttons["Cancel"].firstMatch)
        app.terminate()
    }

    /// Notes a time as a step of the test, which the log shows.
    @MainActor
    private func note(_ what: String, _ seconds: TimeInterval) {
        XCTContext.runActivity(
            named: "LARGE FOLDER \(what): \(String(format: "%.2f", seconds)) s"
        ) { _ in }
    }

    /// How long a turn of the wheel over `list` takes on average, there and back.
    @MainActor
    private func wheelTime(over list: XCUIElement, of overview: XCUIElement) -> TimeInterval {
        let point = overview.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5))
        let start = Date()
        for turn in 0..<(2 * Self.largeWheelTurns) {
            let down = turn < Self.largeWheelTurns
            point.scroll(byDeltaX: 0, deltaY: down ? -Self.largeWheelTurn : Self.largeWheelTurn)
        }
        return Date().timeIntervalSince(start) / TimeInterval(2 * Self.largeWheelTurns)
    }

    /// Made-up letters of each kind: some named as scans, which get a row, and some whose
    /// names fit the folder's pattern.
    private func writeLargeFolder() throws {
        let root = try XCTUnwrap(root)
        let folder = root.appendingPathComponent("Documents/Archive")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for number in 0..<(Self.largeRowCount + Self.largeFittingCount) {
            let kind = number % UIReviewLetters.kinds.count
            let day = number % Self.daysInMonth + 1
            let month = number / Self.daysInMonth % Self.monthsInYear + 1
            let name =
                number < Self.largeRowCount
                ? String(format: "Scan %04d.pdf", number)
                : String(
                    format: "2026.%02d.%02d %@ - Letter %d.pdf", month, day,
                    Self.largeSenders[kind], number)
            try UIReviewLetters.write(
                UIReviewLetters.kinds[kind], dated: "Datum: \(day)-\(month)-2026",
                to: folder.appendingPathComponent(name))
        }
        try seedPattern(
            Self.largePattern, module: Self.largeModule, for: folder, id: Self.largeFolderID,
            root: root)
    }
}
