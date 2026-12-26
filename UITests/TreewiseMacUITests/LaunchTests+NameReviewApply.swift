import XCTest

/// Applying the overview's names renames the files, and Undo Rename gives the old names
/// back (PLAN.md M7, acceptance).
extension LaunchTests {
    @MainActor
    func testApplyingRenamesTheFileAndUndoGivesItsNameBack() throws {
        let folder = try makeHolidayFolder()
        let app = try launchApp()
        let review = try openReview(of: Self.oddName, in: app)
        usePattern("Trip {seq}", in: review)
        let proposal = review.textFields.matching(
            NSPredicate(format: "value BEGINSWITH 'Trip '")
        ).firstMatch
        XCTAssertTrue(proposal.appeared(timeout: Self.launchTimeout), "a name is proposed")
        let proposed = try XCTUnwrap(proposal.value as? String)

        review.buttons["Approve All"].click()
        let rename = review.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Rename 1'"))
            .firstMatch
        XCTAssertTrue(rename.appeared(timeout: Self.launchTimeout), "one is approved")
        rename.click()
        let old = folder.appendingPathComponent(Self.oddName).path
        let new = folder.appendingPathComponent(proposed).path
        XCTAssertTrue(
            app.eventually { FileManager.default.fileExists(atPath: new) }, "the file is renamed")
        XCTAssertFalse(FileManager.default.fileExists(atPath: old))

        let undo = app.buttons["Undo Rename"]
        XCTAssertTrue(undo.appeared(timeout: Self.launchTimeout), "the result shows")
        undo.click()
        XCTAssertTrue(
            app.eventually { FileManager.default.fileExists(atPath: old) }, "its name is back")
        XCTAssertFalse(FileManager.default.fileExists(atPath: new))
    }

    /// A month that a file in the folder has already is said, and the next one is one step
    /// away (ADR 0207).
    @MainActor
    func testAMonthThatIsThereAlreadyIsSaidWithTheNextOneAStepAway() throws {
        let folder = try makeHolidayFolder()
        let month = Date.now.formatted(
            .verbatim(
                "\(year: .defaultDigits).\(month: .twoDigits)", timeZone: .current,
                calendar: Calendar(identifier: .gregorian)))
        try Data("invented".utf8).write(to: folder.appendingPathComponent("Trip \(month).txt"))
        let app = try launchApp()
        let review = try openReview(of: Self.oddName, in: app)
        usePattern("Trip {year}.{month}", in: review)
        let proposal = review.textFields.matching(
            NSPredicate(format: "value BEGINSWITH 'Trip '")
        ).firstMatch
        XCTAssertTrue(proposal.appeared(timeout: Self.launchTimeout), "a name is proposed")
        XCTAssertEqual(proposal.value as? String, "Trip \(month).heic")
        let said = review.staticTexts["There is already a file for this month here, check it"]
        XCTAssertTrue(said.appeared(timeout: Self.launchTimeout))
        let mark = review.descendants(matching: .any)["problemMark"].firstMatch
        XCTAssertTrue(mark.appeared(timeout: Self.launchTimeout), "the row has the mark")
        review.buttons["Next"].firstMatch.click()
        XCTAssertTrue(app.eventually { !said.exists }, "the next month is free")
    }
}
