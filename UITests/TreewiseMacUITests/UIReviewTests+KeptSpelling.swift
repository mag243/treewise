import XCTest

/// A sender's spelling kept from the overview (ADR 0171): names that write a sender with a
/// hyphen where their documents write a space show a repair, the one whose repaired name
/// another file has shows the warning in the repair's place, with the repair's rule, and
/// Keep in the Skip menu makes the hyphen the right spelling, so the names that write the
/// space are the ones repaired. Part of the `names` category: `tools/build.sh uireview
/// names`, or alone `uireview testKeptSpelling`.
extension UIReviewTests {
    private static let keptPattern = "{date:yyyy.MM.dd} {sender} - {text}"
    private static let keptModule = "me.m-domain.treewise.file-name-patterns-advanced"
    private static let keptFolderID = "uireview-kept-spelling"
    /// How long the documents' senders may take to come: the add-on's service starts first.
    private static let readingTimeout: TimeInterval = 120
    private static let repairRule = "Sender spelled as the document spells it"
    /// A file's day in January, the sender as its name writes it, and its number.
    private struct KeptFile {
        let day: Int
        let sender: String
        let number: Int

        var name: String {
            String(format: "2026.01.%02d %@ - Factuur %d.pdf", day, sender, number)
        }
    }

    private static let keptFiles = [
        KeptFile(day: 5, sender: "Kleine-Bakker", number: 1),
        KeptFile(day: 6, sender: "Kleine Bakker", number: 2),
        KeptFile(day: 7, sender: "Kleine Bakker", number: 3),
        // The repair of the first of these two is the name of the second.
        KeptFile(day: 8, sender: "Kleine-Bakker", number: 4),
        KeptFile(day: 8, sender: "Kleine Bakker", number: 4),
    ]

    @MainActor
    func testKeptSpelling() throws {
        try writeKeptSpellingFiles()
        let app = try launch(appearance: nil)
        startTrials(in: app)
        app.go(to: "Documents/Spellings", timeout: Self.timeout)
        let file = app.menuBarItems["File"]
        press(file)
        press(file.menuItems["Suggest Names…"])
        let overview = app.windows.matching(NSPredicate(format: "title BEGINSWITH 'Suggest Names'"))
            .firstMatch
        XCTAssertTrue(overview.waitForExistence(timeout: Self.timeout), "the overview opens")
        let list = overview.outlines.firstMatch
        let repair = list.descendants(matching: .any)["repairMark"].firstMatch
        let repaired = repair.waitForExistence(timeout: Self.readingTimeout)
        let warning = list.descendants(matching: .any)["problemMark"].firstMatch
        let warned = warning.waitForExistence(timeout: Self.timeout)
        settleScreen()
        review(overview, as: "kept-spelling-repairs", appearance: nil)
        XCTAssertTrue(repaired, "a name with a hyphen in its sender shows a repair")
        XCTAssertTrue(warned, "a repair to a name another file has shows the warning")
        guard repaired, warned else { return }
        XCTAssertEqual(warning.label, Self.repairRule, "the warning says the repair's rule")

        press(Self.keptText(Self.keptFiles[0].name, in: list))
        // A pull-down button is a menu button to XCUITest.
        let skip = list.menuButtons["Skip"].firstMatch
        XCTAssertTrue(skip.waitForExistence(timeout: Self.timeout), "the selected row has Skip")
        press(skip)
        let keep = app.menuItems["Keep “Kleine-Bakker” as the Spelling"].firstMatch
        XCTAssertTrue(keep.waitForExistence(timeout: Self.timeout), "Skip offers to keep it")
        press(keep)
        for file in Self.keptFiles[1...2] {
            let kept = KeptFile(day: file.day, sender: "Kleine-Bakker", number: file.number).name
            XCTAssertTrue(
                Self.keptText(kept, in: list).waitForExistence(timeout: Self.timeout),
                "the name that writes a space is repaired to \(kept)")
        }
        settleScreen()
        review(overview, as: "kept-spelling-kept", appearance: nil)
        press(overview.buttons["Cancel"].firstMatch)
        app.terminate()
    }

    @MainActor
    private static func keptText(_ value: String, in list: XCUIElement) -> XCUIElement {
        list.staticTexts.matching(NSPredicate(format: "value == %@", value)).firstMatch
    }

    /// Made-up invoices that all name `Kleine Bakker B.V.` as their sender, and the pattern
    /// their names fit in the folder's settings.
    private func writeKeptSpellingFiles() throws {
        let root = try XCTUnwrap(root)
        let folder = root.appendingPathComponent("Documents/Spellings")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let invoice = UIReviewLetters.kinds[0]
        for file in Self.keptFiles {
            try UIReviewLetters.write(
                invoice, dated: "Datum: \(file.day)-1-2026",
                to: folder.appendingPathComponent(file.name))
        }
        try seedPattern(
            Self.keptPattern, module: Self.keptModule, for: folder, id: Self.keptFolderID,
            root: root)
    }
}
