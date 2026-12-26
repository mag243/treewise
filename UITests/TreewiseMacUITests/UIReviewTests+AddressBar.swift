import XCTest

/// Typing in the address bar in the UI review (ADR 0103, 0208): the list below it with a long
/// name, both kinds of heading and nothing found, in three languages and in a narrow window.
extension UIReviewTests {
    private static let long =
        "Letters and agreements with the municipality about the maintenance of the building 2026"

    @MainActor
    func testAddressBar() throws {
        let root = try XCTUnwrap(root)
        try FileManager.default.createDirectory(
            at: root.appendingPathComponent("Documents/\(Self.long)/2026"),
            withIntermediateDirectories: true)
        for (language, size) in [("en", "1000x640"), ("nl", "1000x640"), ("de", "640x420")] {
            let app = try launch(
                appearance: nil,
                with: ["-AppleLanguages", "(\(language))", "-TreewiseWindowSize", size])
            let window = app.windows.firstMatch
            let row = window.buttons["goToFolderRow"].firstMatch
            app.typeKey("l", modifierFlags: .command)
            XCTAssertTrue(row.waitForExistence(timeout: Self.timeout), "the list opens")
            settleScreen()
            review(window, as: "address-bar-open-\(language)", appearance: nil)
            app.typeText("Documents/Letters")
            app.typeKey(.tab, modifierFlags: [])
            settleScreen()
            review(window, as: "address-bar-path-\(language)", appearance: nil)
            app.typeKey("a", modifierFlags: .command)
            app.typeText("26")
            XCTAssertTrue(row.waitForExistence(timeout: Self.timeout), "names are found")
            settleScreen()
            review(window, as: "address-bar-names-\(language)", appearance: nil)
            app.typeText(" zzz")
            settleScreen()
            review(window, as: "address-bar-nothing-\(language)", appearance: nil)
            // A path too long for a narrow bar, which starts with «.
            app.typeKey(.escape, modifierFlags: [])
            app.go(
                to: "Documents/\(Self.long)/2026", timeout: Self.timeout, title: "2026")
            settleScreen()
            review(window, as: "address-bar-deep-\(language)", appearance: nil)
            app.terminate()
        }
    }
}
