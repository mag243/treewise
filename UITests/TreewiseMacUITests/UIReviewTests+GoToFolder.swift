import XCTest

/// Go to Folder in the UI review (ADR 0103, 0205): the recent folders before typing, both
/// groups with a long name among them, and nothing found, in three languages.
extension UIReviewTests {
    private static let longFolder =
        "Letters and agreements with the municipality about the maintenance of the building 2026"

    @MainActor
    func testGoToFolder() throws {
        let root = try XCTUnwrap(root)
        try FileManager.default.createDirectory(
            at: root.appendingPathComponent("Documents/\(Self.longFolder)"),
            withIntermediateDirectories: true)
        for language in ["en", "nl", "de"] {
            let app = try launch(appearance: nil, with: ["-AppleLanguages", "(\(language))"])
            let panel = app.descendants(matching: .any)["goToFolder"].firstMatch
            for folder in ["administration", "contract", "taxes", "2028"] {
                openGoToFolder(panel, in: app)
                app.typeText(folder)
                let row = panel.buttons["goToFolderRow"].firstMatch
                XCTAssertTrue(row.waitForExistence(timeout: Self.timeout), "\(folder) is found")
                app.typeKey(.return, modifierFlags: [])
                XCTAssertTrue(panel.waitForNonExistence(timeout: Self.timeout), "it opens")
                settleScreen()
            }
            openGoToFolder(panel, in: app)
            settleScreen()
            review(panel, as: "go-to-folder-recent-\(language)", appearance: nil)
            app.typeText("26")
            settleScreen()
            review(panel, as: "go-to-folder-found-\(language)", appearance: nil)
            review(app.windows.firstMatch, as: "go-to-folder-window-\(language)", appearance: nil)
            app.typeText(" zzz")
            settleScreen()
            review(panel, as: "go-to-folder-nothing-\(language)", appearance: nil)
            app.terminate()
        }
    }

    @MainActor
    private func openGoToFolder(_ panel: XCUIElement, in app: XCUIApplication) {
        app.typeKey("g", modifierFlags: [.command, .shift])
        XCTAssertTrue(panel.waitForExistence(timeout: Self.timeout), "the field comes")
    }
}
