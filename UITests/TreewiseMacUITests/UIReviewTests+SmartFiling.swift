import XCTest

/// The UI review's walk through Smart Filing (ADR 0185, ADR 0188): `tools/build.sh uireview
/// smartFiling`. In beta it works with a key only, which the script makes and the walk enters
/// as a user does (ADR 0197).
extension UIReviewTests {
    /// How long learning from the invented folders may take: every document is read.
    private static let learningTimeout: TimeInterval = 60
    private static let documentsPerFolder = 12
    /// The year under way is half full, so its series has numbers left to give.
    private static let documentsThisYear = 6
    private static let thisYear = 2028
    /// The folders of a second place to learn from: more than its report's list shows.
    private static let manyFolders = 14
    private static let documentsInEachOfMany = 4
    /// Names as long as a user's own may be, which every title and question has to take.
    private static let longName =
        "Correspondence with the Housing Association and the Municipality"
    private static let longSubject = "Letters and agreements about the maintenance of the building"
    /// A pattern without a number, so two letters of one day get one name and clash.
    private static let salaryPattern = "Payslip {date:yyyy-MM-dd}"
    private static let salaryFolderID = "uireview-salary"

    /// A folder, who sends its documents, and the words they use.
    private struct Theme {
        let folder: String
        let sender: String
        let words: [String]
    }

    private static let themes = [
        Theme(
            folder: "Salary", sender: "Northwind B.V.",
            words: [
                "payslip", "gross", "wages", "holiday", "allowance", "pension", "hours", "period",
            ]),
        Theme(
            folder: "Insurance", sender: "Lighthouse Verzekeringen N.V.",
            words: [
                "policy", "premium", "coverage", "damage", "claims", "insured", "renewal", "broker",
            ]),
        Theme(
            folder: "Energy", sender: "Windmill Energie B.V.",
            words: [
                "meter", "electricity", "kilowatt", "supply", "network", "tariff", "usage",
                "charge",
            ]),
    ]

    @MainActor
    func testSmartFiling() throws {
        try seedSmartFiling()
        try eachAppearance(smartFiling)
    }

    /// From pointing at a folder to filing: Settings, the report, a watched folder, and the
    /// bar for one file and for several.
    @MainActor
    private func smartFiling(appearance: String?) throws {
        let root = try XCTUnwrap(root)
        let app = try launch(appearance: appearance)
        startTrials(in: app)
        app.typeKey(",", modifierFlags: .command)
        let window = app.windows[Self.settingsWindow]
        XCTAssertTrue(window.waitForExistence(timeout: Self.timeout), "Settings opens")
        try enterLicence(in: window, appearance: appearance)
        open("Smart Filing", in: window)
        review(window, as: "smart-filing-empty", appearance: appearance, isSettingsPane: true)
        learn(from: root.appendingPathComponent("Papers"), in: window, app, appearance)
        learn(
            from: root.appendingPathComponent(Self.longName), in: window, app, appearance,
            as: "-many")
        watch(root.appendingPathComponent("Inbox"), in: window, app, appearance)
        pointInsideAndAbove(root, in: window, app, appearance)
        resizeSmartFilingSheets(in: window)
        app.typeKey("w", modifierFlags: .command)
        reviewSmartFilingBars(in: app, appearance: appearance)
        reviewFolderDetails(in: app, appearance: appearance)
    }

    /// Smart Filing's card in beta, which offers no trial, then the key entered that opens it,
    /// and the card with its licence (ADR 0197).
    @MainActor
    private func enterLicence(in window: XCUIElement, appearance: String?) throws {
        let key = try XCTUnwrap(ProcessInfo.processInfo.environment["UIREVIEW_LICENCE"])
        open("Add-ons", in: window)
        let list = window.tables.firstMatch
        choose("Smart Filing", in: list)
        XCTAssertFalse(window.buttons["Try for 14 Days"].exists, "no trial while in beta")
        XCTAssertFalse(
            window.toolbars.buttons["Smart Filing"].exists, "nothing of it without a licence")
        review(window, as: "smart-filing-beta", appearance: appearance, isSettingsPane: true)
        press(window.buttons["Enter Licence Key…"])
        let field = window.sheets.textViews["Licence key"]
        XCTAssertTrue(field.waitForExistence(timeout: Self.timeout), "a key can be entered")
        press(field)
        field.typeText(key)
        press(window.sheets.buttons["Add"])
        let ok = window.sheets.buttons["OK"]
        XCTAssertTrue(ok.waitForExistence(timeout: Self.timeout), "the key unlocks the add-on")
        press(ok)
        XCTAssertTrue(ok.waitForNonExistence(timeout: Self.timeout), "the message closes")
        settleScreen()
        choose("Smart Filing", in: list)
        review(window, as: "smart-filing-licensed", appearance: appearance, isSettingsPane: true)
    }

    /// Points at a folder to learn from, reads it, and looks at the report.
    @MainActor
    private func learn(
        from folder: URL, in window: XCUIElement, _ app: XCUIApplication, _ appearance: String?,
        as variant: String = ""
    ) {
        press(window.buttons["Add Folder to Learn From"])
        choose(folder, in: window, app)
        let read = window.sheets.buttons["smartFilingRead"]
        XCTAssertTrue(read.waitForExistence(timeout: Self.timeout), "what will be read shows")
        XCTAssertTrue(read.becameHittable(timeout: Self.timeout), "the documents are counted")
        settleScreen()
        review(window, as: "smart-filing-learn" + variant, appearance: appearance)
        press(read)
        // The folders pointed at before are read already, so this one is chosen first.
        let row = window.tables.staticTexts[folder.lastPathComponent]
        XCTAssertTrue(row.waitForExistence(timeout: Self.timeout), "the folder is listed")
        if !window.sheets.firstMatch.exists { press(row) }
        let report = window.buttons["Report…"]
        let isRead = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "enabled == true"), object: report)
        XCTAssertEqual(
            XCTWaiter.wait(for: [isRead], timeout: Self.learningTimeout), .completed,
            "the folder is read")
        settleScreen()
        let done = window.sheets.buttons["Done"]
        // The report comes by itself where it has something to ask.
        if !done.exists { press(report) }
        XCTAssertTrue(done.waitForExistence(timeout: Self.timeout), "the report opens")
        XCTAssertTrue(
            window.sheets.tables["smartFilingReportFolders"].exists, "it lists every folder")
        settleScreen()
        review(window, as: "smart-filing-report" + variant, appearance: appearance)
        press(done)
        XCTAssertTrue(done.waitForNonExistence(timeout: Self.timeout), "the report closes")
    }

    /// Points at a folder inside the one learned from, which is refused, and at one above it,
    /// which asks to replace it; Cancel leaves the list as it is.
    @MainActor
    private func pointInsideAndAbove(
        _ root: URL, in window: XCUIElement, _ app: XCUIApplication, _ appearance: String?
    ) {
        press(window.buttons["Add Folder to Learn From"])
        choose(root.appendingPathComponent("Papers/2028"), in: window, app)
        let ok = window.sheets.buttons["OK"]
        XCTAssertTrue(ok.waitForExistence(timeout: Self.timeout), "a folder inside is refused")
        settleScreen()
        review(window, as: "smart-filing-inside", appearance: appearance)
        press(ok)
        XCTAssertTrue(ok.waitForNonExistence(timeout: Self.timeout), "the message closes")
        press(window.buttons["Add Folder to Learn From"])
        choose(root, in: window, app)
        let replace = window.sheets.buttons["Replace"]
        XCTAssertTrue(replace.waitForExistence(timeout: Self.timeout), "one above asks first")
        settleScreen()
        review(window, as: "smart-filing-above", appearance: appearance)
        press(window.sheets.buttons["Cancel"])
        XCTAssertTrue(replace.waitForNonExistence(timeout: Self.timeout), "the question closes")
    }

    /// Has a folder watched, with the files already there.
    @MainActor
    private func watch(
        _ folder: URL, in window: XCUIElement, _ app: XCUIApplication, _ appearance: String?
    ) {
        press(window.buttons["Add Folder to Watch"])
        choose(folder, in: window, app)
        let watch = window.sheets.buttons["Watch"]
        XCTAssertTrue(watch.waitForExistence(timeout: Self.timeout), "what is proposed shows")
        press(
            window.sheets.checkBoxes.matching(
                NSPredicate(format: "title BEGINSWITH 'Also suggest'")
            ).firstMatch)
        settleScreen()
        review(window, as: "smart-filing-watch", appearance: appearance)
        press(watch)
        XCTAssertTrue(watch.waitForNonExistence(timeout: Self.timeout), "the sheet closes")
        settleScreen()
        review(window, as: "smart-filing-settings", appearance: appearance, isSettingsPane: true)
    }

    /// The bar for a file with a folder, one without, and several; the review of several,
    /// where a later letter wants the name an earlier one got.
    @MainActor
    private func reviewSmartFilingBars(in app: XCUIApplication, appearance: String?) {
        let window = app.windows.firstMatch
        app.go(to: "Inbox", timeout: Self.timeout)
        let known = window.tables.staticTexts["letter 1.txt"]
        XCTAssertTrue(known.waitForExistence(timeout: Self.timeout), "the folder's files show")
        settleScreen()
        review(window, as: "smart-filing-marks", appearance: appearance)
        press(known)
        let file = window.buttons["smartFilingBarFile"]
        XCTAssertTrue(file.waitForExistence(timeout: Self.timeout), "the bar names its folder")
        settleScreen()
        review(window, as: "smart-filing-bar-one", appearance: appearance)
        press(window.tables.staticTexts["recipe.txt"])
        settleScreen()
        review(window, as: "smart-filing-bar-unknown", appearance: appearance)
        app.typeKey("a", modifierFlags: .command)
        let several = window.buttons["smartFilingBarReview"]
        XCTAssertTrue(several.waitForExistence(timeout: Self.timeout), "several are reviewed")
        settleScreen()
        review(window, as: "smart-filing-bar-several", appearance: appearance)
        press(several)
        let files = window.sheets.buttons["smartFilingReviewFile"]
        XCTAssertTrue(files.waitForExistence(timeout: Self.timeout), "the review opens")
        let payslips = window.sheets.textFields.matching(
            NSPredicate(format: "value BEGINSWITH 'Payslip'"))
        XCTAssertEqual(payslips.count, 2, "two letters get the one name of the folder's pattern")
        let scans = window.sheets.textFields.matching(
            NSPredicate(format: "value BEGINSWITH 'Scan '"))
        XCTAssertEqual(scans.count, 1, "the insurance letter gets the next number of its folder")
        XCTAssertTrue(
            window.sheets.staticTexts["smartFilingReviewProblem"].exists,
            "the later letter says why it waits, without the pointer on it")
        XCTAssertTrue(
            window.sheets.staticTexts["smartFilingReviewPattern"].exists,
            "Salary's head shows the pattern its letters are named by")
        settleScreen()
        review(window, as: "smart-filing-review", appearance: appearance)
        sendOneFileElsewhere(in: window, app, appearance: appearance)
        press(window.sheets.buttons["Cancel"])
        XCTAssertTrue(files.waitForNonExistence(timeout: Self.timeout), "Cancel closes it")
    }

    /// Sends the later letter of the two that want one name to a folder of its own, by its
    /// own button (ADR 0188): it leaves its group, and the clash with it.
    @MainActor
    private func sendOneFileElsewhere(
        in window: XCUIElement, _ app: XCUIApplication, appearance: String?
    ) {
        let buttons = window.sheets.buttons.matching(identifier: "smartFilingReviewFileFolder")
        XCTAssertEqual(buttons.count, 3, "each file with a folder has a button of its own")
        press(window.sheets.buttons["Other Folder for letter 3.txt"])
        let other = app.menuItems["Other Folder…"]
        XCTAssertTrue(other.waitForExistence(timeout: Self.timeout), "its menu opens")
        press(other)
        guard let root else { return XCTFail("the walk has a root folder") }
        choose(root.appendingPathComponent("Papers/Accountant"), in: window, app)
        let head = window.sheets.staticTexts.matching(
            NSPredicate(format: "value ENDSWITH 'Accountant'"))
        XCTAssertTrue(head.firstMatch.waitForExistence(timeout: Self.timeout), "its folder shows")
        XCTAssertFalse(
            window.sheets.staticTexts["smartFilingReviewProblem"].exists,
            "the letter left the clash behind")
        settleScreen()
        review(window, as: "smart-filing-review-moved", appearance: appearance)
    }

    /// Chooses `folder` in the panel on `window`, by its path.
    @MainActor
    private func choose(_ folder: URL, in window: XCUIElement, _ app: XCUIApplication) {
        let choose = window.sheets.buttons["Choose"]
        XCTAssertTrue(choose.waitForExistence(timeout: Self.timeout), "the panel opens")
        app.typeKey("g", modifierFlags: [.command, .shift])
        // A path typed before Go to Folder is there opens it again by its first slash, and
        // it then lies over Choose.
        let path = app.textFields["PathTextField"]
        XCTAssertTrue(path.waitForExistence(timeout: Self.timeout), "Go to Folder opens")
        app.typeText(folder.path + "\r")
        XCTAssertTrue(path.waitForNonExistence(timeout: Self.timeout), "Go to Folder closes")
        press(choose)
    }

    /// A second place to learn from, with many folders and names as long as a user's own.
    private func seedManyFolders(_ write: (_ text: String, _ path: String) throws -> Void) throws {
        for folder in 1...Self.manyFolders {
            for number in 0..<Self.documentsInEachOfMany {
                let text = Self.letter(folder % Self.themes.count, number, year: Self.thisYear)
                try write(
                    text, "\(Self.longName)/\(folder) \(Self.longSubject)/Letter \(number).txt")
            }
        }
        // Two folders of one name, told apart by the one above.
        for (theme, customer) in ["Acme", "Globex"].enumerated() {
            for number in 0..<Self.documentsInEachOfMany {
                let text = Self.letter(theme, number, year: Self.thisYear)
                try write(text, "\(Self.longName)/\(customer)/Invoices/\(number).txt")
            }
        }
    }

    /// Folders that are in order in two years, a folder of copies, and an inbox with three
    /// letters that belong in them, two of which get one name, and one that does not.
    private func seedSmartFiling() throws {
        let root = try XCTUnwrap(root)
        func write(_ text: String, to path: String) throws {
            let file = root.appendingPathComponent(path)
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(text.utf8).write(to: file)
        }
        for year in [Self.thisYear - 1, Self.thisYear] {
            let count = year == Self.thisYear ? Self.documentsThisYear : Self.documentsPerFolder
            for (theme, about) in Self.themes.enumerated() {
                for number in 0..<count {
                    let text = Self.letter(theme, number, year: year)
                    try write(text, to: "Papers/\(year)/\(about.folder)/Scan \(number).txt")
                    if theme == 0 {
                        try write(text, to: "Papers/Accountant/Copy \(year) \(number).txt")
                    }
                }
            }
        }
        try seedManyFolders(write)
        try write(Self.letter(0, 3, year: 2028), to: "Inbox/letter 1.txt")
        try write(Self.letter(1, 4, year: 2028), to: "Inbox/letter 2.txt")
        try write(Self.letter(0, 3, year: 2028), to: "Inbox/letter 3.txt")
        try write(
            "Dear reader\nflour butter sugar oven apples cinnamon\n", to: "Inbox/recipe.txt")
        try seedPattern(
            Self.salaryPattern, module: "me.m-domain.treewise.file-name-patterns",
            for: root.appendingPathComponent("Papers/2028/Salary"), id: Self.salaryFolderID,
            root: root)
    }

    /// An invented document: its sender, its date and all but one of its folder's words.
    private static func letter(_ theme: Int, _ number: Int, year: Int) -> String {
        let about = themes[theme]
        let words = about.words.enumerated()
            .filter { $0.offset != number % about.words.count }.map(\.element)
        return "\(about.sender)\nDate: 0\(number % 9 + 1)-03-\(year)\n"
            + words.joined(separator: " ") + "\n"
    }
}
