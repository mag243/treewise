import Testing
import TreewiseCore
import TreewiseTestSupport
import TreewiseUI

/// A selection asked for before its folder is shown, as for a file another app asks
/// Treewise to show (ADR 0177).
@MainActor
@Suite struct BrowserStateAwaitedSelectionTests {
    private func selection(of browser: BrowserState) -> Set<FileItem.ID> {
        browser.content(of: browser.layout.focusedPane.activeTabID).selection
    }

    @Test func selectsAtOnceInAFolderAlreadyShown() async {
        let browser = await makeBrowser()
        let tab = browser.layout.focusedPane.activeTabID

        await browser.selectOnceShown(["doc2"], in: tab)

        #expect(selection(of: browser) == ["doc2"])
        #expect(browser.revealRequest == "doc2")
    }

    @Test func selectsOnceTheFolderIsRead() async {
        let browser = BrowserState(
            fileSystem: Fixture.standard, watcher: ManualFolderWatcher(), startFolder: "invoices",
            settings: BrowserSettings(store: MemorySettingsStore()))
        let tab = browser.layout.focusedPane.activeTabID

        await browser.selectOnceShown(["inv2", "inv1"], in: tab)
        #expect(selection(of: browser).isEmpty, "nothing is shown yet")
        await browser.start()

        #expect(selection(of: browser) == ["inv1", "inv2"])
        #expect(browser.revealRequest == "inv2", "the first asked for is scrolled to")
    }

    @Test func leavesOutWhatTheFolderDoesNotShow() async {
        let browser = await makeBrowser()
        let tab = browser.layout.focusedPane.activeTabID

        await browser.selectOnceShown(["gone", "doc2"], in: tab)

        #expect(selection(of: browser) == ["doc2"])
    }

    @Test func readsTheFolderAgainForAFileItDoesNotShowYet() async throws {
        let fileSystem = ChangingFileSystem()
        let browser = await makeBrowser(fileSystem: fileSystem)
        let tab = browser.layout.focusedPane.activeTabID
        let sibling = try await fileSystem.item(at: "doc2")
        fileSystem.add(
            FileItem(
                id: "new", name: "Download.zip", kind: .file, parentID: sibling.parentID,
                volume: sibling.volume))
        #expect(!browser.focusedNames.contains("Download.zip"), "no watcher told the window")

        await browser.selectOnceShown(["new"], in: tab)

        #expect(selection(of: browser) == ["new"])
        #expect(browser.revealRequest == "new")
    }

    @Test func aSelectionAskedForAnotherFolderIsDropped() async {
        let browser = BrowserState(
            fileSystem: Fixture.standard, watcher: ManualFolderWatcher(), startFolder: "invoices",
            settings: BrowserSettings(store: MemorySettingsStore()))
        let tab = browser.layout.focusedPane.activeTabID
        await browser.selectOnceShown(["inv1"], in: tab)

        await browser.navigate(pane: 0, to: "documents")
        await browser.navigate(pane: 0, to: "invoices")

        #expect(selection(of: browser).isEmpty, "it was asked of the folder as first opened")
    }
}
