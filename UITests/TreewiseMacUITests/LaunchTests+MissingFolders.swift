import XCTest

/// The folders of the year before that a year's folder lacks (ADR 0102) are offered in every
/// build (ADR 0184): by the bar, by Add Missing Folders… and with the checkbox in Settings.
/// What the bar offers is left to `TemplateBarMissingTests`.
extension LaunchTests {
    @MainActor
    func testMissingFoldersAreOfferedInAYearsFolder() throws {
        let administration = try XCTUnwrap(root).appendingPathComponent("Administration")
        for path in ["2026/Tax", "2026/Receipts", "2027/Receipts"] {
            try FileManager.default.createDirectory(
                at: administration.appendingPathComponent(path), withIntermediateDirectories: true)
        }
        let app = try launchApp()
        let window = app.windows.firstMatch
        let folder = window.tables.staticTexts["Administration"]
        XCTAssertTrue(folder.appeared(timeout: Self.launchTimeout))
        folder.doubleClick()
        let year = window.tables.staticTexts["2027"]
        XCTAssertTrue(year.appeared(timeout: Self.launchTimeout))
        year.rightClick()
        let menu = window.tables.menus.firstMatch
        XCTAssertTrue(
            menu.submenuItem("New Folders from Template", in: "Folder Structure").appeared(
                timeout: Self.launchTimeout),
            "the year's menu shows its template items")
        XCTAssertTrue(
            menu.submenuItem("Add Missing Folders from 2026…", in: "Folder Structure").exists,
            "the menu offers the folders of the year before")
        app.typeKey(.escape, modifierFlags: [])
        year.doubleClick()
        XCTAssertTrue(window.tables.staticTexts["Receipts"].appeared(timeout: Self.launchTimeout))
        XCTAssertTrue(
            window.staticTexts["templateBarText"].appeared(timeout: Self.launchTimeout),
            "the bar in 2027 offers them too")
        let templates = openTemplatesTab(in: app)
        XCTAssertTrue(
            templates.tables["templatesList"].appeared(timeout: Self.launchTimeout))
        XCTAssertTrue(
            templates.checkBoxes["offersMissingFolders"].exists, "Settings has its checkbox")
    }
}
