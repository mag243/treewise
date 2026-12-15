import XCTest

/// Names suggested by example of the selection (ADR 0175).
extension LaunchTests {
    private static let examples = ["Trip - Beach.heic", "Trip - Dunes.heic", "Trip - Pier.heic"]
    private static let others = ["Harbour.heic", "IMG_4411.heic", "Lighthouse.heic", "Sunset.heic"]

    @MainActor
    func testSuggestsNamesByExampleOfTheSelection() throws {
        let folder = try XCTUnwrap(root).appendingPathComponent("Mixed", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for name in Self.examples + Self.others {
            try writePhoto(to: folder.appendingPathComponent(name))
        }
        let app = try launchApp()
        let mixed = app.tables.staticTexts["Mixed"]
        XCTAssertTrue(mixed.appeared(timeout: Self.launchTimeout))
        mixed.doubleClick()
        let first = app.tables.staticTexts[Self.examples[0]]
        let last = app.tables.staticTexts[Self.examples[2]]
        XCTAssertTrue(last.appeared(timeout: Self.launchTimeout), "Mixed opens")
        first.click()
        XCUIElement.perform(withKeyModifiers: .shift) { last.click() }
        last.rightClick()
        let byExample = app.tables.menus.submenuItem(
            "By Example of Selection…", in: "Suggest Names")
        XCTAssertTrue(byExample.appeared(timeout: Self.launchTimeout), "the command is offered")
        XCTAssertTrue(byExample.isEnabled, "with three files selected")
        byExample.click()

        let review = app.windows.matching(NSPredicate(format: "title BEGINSWITH 'Suggest Names'"))
            .firstMatch
        XCTAssertTrue(review.appeared(timeout: Self.launchTimeout), "the overview opens")
        XCTAssertTrue(
            review.outlines.staticTexts[Self.others[2]].appeared(timeout: Self.launchTimeout),
            "it lists the folder's other files")
        let origin = review.descendants(matching: .any).matching(
            NSPredicate(
                format: "label CONTAINS %@ OR value CONTAINS %@",
                "recognized in the 3 selected files", "recognized in the 3 selected files")
        ).firstMatch
        XCTAssertTrue(
            origin.appeared(timeout: Self.launchTimeout), "the pattern comes from the examples")
        XCTAssertTrue(
            review.buttons["Save Folder Settings"].appeared(timeout: Self.launchTimeout),
            "which can be kept without renaming")
        review.buttons["Cancel"].firstMatch.click()
    }
}
