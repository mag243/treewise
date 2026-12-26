import XCTest

/// Dragging to a folder in Finder, whatever view the user has it in.
extension LaunchTests {
    /// Shows `folder` in its parent's window in Finder, drags `element` onto it,
    /// and closes the window. The empty part of a window would not do: with the
    /// user's Finder in columns, that may be the column of a folder further up.
    @MainActor
    func drag(_ element: XCUIElement, in app: XCUIApplication, to folder: URL) throws {
        let finder = XCUIApplication(bundleIdentifier: "com.apple.finder")
        let parent = folder.deletingLastPathComponent()
        NSWorkspace.shared.open(parent)
        let finderWindow = finder.windows[parent.lastPathComponent]
        XCTAssertTrue(finderWindow.appeared(timeout: Self.launchTimeout), "Finder shows the folder")
        defer { closeFinderWindowsOfThisTest() }
        finder.activate()
        let named = NSPredicate(
            format: "value == %@ OR label == %@ OR title == %@ OR identifier == %@",
            argumentArray: Array(repeating: folder.lastPathComponent, count: 4))
        // Shown in the user's view first, so that it is known which view that is.
        XCTAssertTrue(
            finderWindow.descendants(matching: .any).matching(named).firstMatch
                .appeared(timeout: Self.launchTimeout), "Finder lists it")
        let target = finderWindow.images.matching(named).firstMatch
        let view = showAsIcons(finderWindow, until: target, in: finder)
        defer { restore(view, of: finderWindow, in: finder) }
        XCTAssertTrue(target.appeared(timeout: Self.launchTimeout), "with its icon")
        // Finder places each new window further down, under Treewise's.
        let grab = finderWindow.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0))
            .withOffset(CGVector(dx: 0, dy: Self.finderGrabHeight))
        // Only as far up as it takes, so that it stays on its own display.
        let excess = target.frame.maxY + Self.finderGap - app.windows.firstMatch.frame.minY
        if excess > 0 {
            grab.click(
                forDuration: Self.dragHold,
                thenDragTo: grab.withOffset(CGVector(dx: 0, dy: -excess)))
        }
        app.activate()
        guard !app.windows.firstMatch.frame.intersects(target.frame) else {
            throw XCTSkip("Treewise covers the folder in Finder")
        }
        let middle = CGVector(dx: 0.5, dy: 0.5)
        element.coordinate(withNormalizedOffset: middle).click(
            forDuration: Self.dragHold,
            thenDragTo: target.coordinate(withNormalizedOffset: middle),
            withVelocity: .slow, thenHoldForDuration: Self.dragHold)
    }

    /// Shows a window of Finder as icons, and returns the key of the view it had,
    /// or `nil` when it shows `icon` already.
    @MainActor
    private func showAsIcons(
        _ window: XCUIElement, until icon: XCUIElement, in finder: XCUIApplication
    ) -> String? {
        if icon.exists { return nil }
        let view = window.browsers.firstMatch.exists ? Self.columnsKey : Self.listKey
        finder.typeKey(Self.iconsKey, modifierFlags: .command)
        return view
    }

    /// Gives the window its view back: Finder opens the user's next windows in the last one chosen.
    @MainActor
    private func restore(_ view: String?, of window: XCUIElement, in finder: XCUIApplication) {
        guard let view else { return }
        finder.activate()
        window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0))
            .withOffset(CGVector(dx: 0, dy: Self.finderGrabHeight)).click()
        finder.typeKey(view, modifierFlags: .command)
    }

    /// Closes what this test opened in Finder, also after an earlier run:
    /// each window left open makes Finder place the next one further down.
    @MainActor
    func closeFinderWindowsOfThisTest() {
        let finder = XCUIApplication(bundleIdentifier: "com.apple.finder")
        let ours = finder.windows.matching(
            NSPredicate(
                format: "title BEGINSWITH 'OutsideTreewise-' OR title BEGINSWITH 'TreewiseUITests-'"
            ))
        while ours.firstMatch.exists {
            finder.activate()
            // Activating raises Finder's last window, which need not be ours;
            // the Window menu raises the one with this title. It is found by
            // place, just before Help, as its title follows the Mac's language.
            let window = ours.firstMatch
            let items = finder.menuBars.firstMatch.menuBarItems
            let windowMenu = items.element(boundBy: items.count - 2)
            windowMenu.click()
            windowMenu.menuItems[window.title].click()
            window.buttons[XCUIIdentifierCloseWindow].click()
        }
    }

    /// Finder's keys for its views, with ⌘.
    private static let iconsKey = "1"
    private static let listKey = "2"
    private static let columnsKey = "3"

    private static let finderGrabHeight: CGFloat = 8
    private static let finderGap: CGFloat = 20

    private static let dragHold: TimeInterval = 0.6
}
