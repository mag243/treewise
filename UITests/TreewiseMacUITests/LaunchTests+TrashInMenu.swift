import XCTest

/// Move to Trash comes last in a file's context menu, in a group of its own, far from the
/// commands clicked most, so it is not clicked by accident (owner, 2026-12-05).
extension LaunchTests {
    @MainActor
    func testContextMenuEndsWithMoveToTrash() throws {
        let app = try launchApp()
        let notes = app.tables.staticTexts["Notes.md"]
        XCTAssertTrue(notes.appeared(timeout: Self.launchTimeout))
        notes.rightClick()
        let menu = app.tables.menus.firstMatch
        XCTAssertTrue(menu.appeared(timeout: Self.launchTimeout))
        // The menu's own items, not those of its submenus.
        let titles = menu.children(matching: .menuItem).allElementsBoundByIndex.map(\.title)
            .filter { !$0.isEmpty }
        XCTAssertEqual(titles.last, "Move to Trash", "the menu reads \(titles)")
        app.typeKey(.escape, modifierFlags: [])
    }
}
