import Foundation
import Testing
import TreewiseCore
import TreewiseTestSupport

@testable import TreewiseUI

/// Searching in the folders below the one shown (ADR 0202).
@MainActor
@Suite struct BrowserStateSearchTests {
    let fileSystem = ChangingFileSystem()

    /// A window in Documents that looks for `text` in the subfolders too, and has ended.
    private func searching(
        _ text: String, watcher: ManualFolderWatcher = ManualFolderWatcher()
    ) async -> (BrowserState, TabModel.ID) {
        let browser = await makeBrowser(fileSystem: fileSystem, watcher: watcher)
        let tab = browser.layout.focusedPane.activeTabID
        browser.setSearchesSubfolders(true, in: tab)
        browser.setQuery(text, in: tab)
        #expect(await ended(browser, tab))
        return (browser, tab)
    }

    private func ended(_ browser: BrowserState, _ tab: TabModel.ID) async -> Bool {
        await eventuallyOnDisk { !browser.content(of: tab).isSearching }
    }

    @Test func findsWhatIsInSubfolders() async {
        let (browser, tab) = await searching("pdf")
        #expect(
            browser.focusedNames == [
                "Heat pump manual.pdf", "Invoice 2026-08.pdf", "Invoice 2026-09.pdf",
                "Lease agreement.pdf",
            ])
        #expect(browser.content(of: tab).showsResults)
    }

    @Test func aSlowLocationIsSearchedThroughItsList() async {
        let browser = await makeBrowser(fileSystem: fileSystem)
        let catalog = FolderCatalog(root: "documents", interval: .zero) { [fileSystem] folder in
            try await fileSystem.contents(of: folder)
        }
        browser.catalogs = FolderCatalogs([catalog]) { _, _ in true }
        let tab = browser.layout.focusedPane.activeTabID
        browser.setSearchesSubfolders(true, in: tab)
        browser.setQuery("pdf", in: tab)
        #expect(await ended(browser, tab))
        #expect(browser.focusedNames.count == 4)
        fileSystem.remove("invoices")
        await browser.noteChanged(["documents"])
        browser.setQuery("invoice", in: tab)
        #expect(await ended(browser, tab))
        #expect(browser.focusedNames == [], "a folder that went takes its files along")
    }

    @Test func looksInTheFolderShownUntilAskedOtherwise() async {
        let browser = await makeBrowser(fileSystem: fileSystem)
        let tab = browser.layout.focusedPane.activeTabID
        browser.setQuery("pdf", in: tab)
        #expect(browser.focusedNames == ["Lease agreement.pdf"])
        #expect(!browser.content(of: tab).isSearching)
        browser.setSearchesSubfolders(true, in: tab)
        #expect(await ended(browser, tab))
        #expect(browser.focusedNames.count == 4)
        browser.setSearchesSubfolders(false, in: tab)
        #expect(browser.focusedNames == ["Lease agreement.pdf"])
    }

    @Test func theChoiceStaysForTheNextSearchButNotForOneUnderWay() async {
        let settings = BrowserSettings(store: MemorySettingsStore())
        let first = await makeBrowser(fileSystem: fileSystem, settings: settings)
        let second = await makeBrowser(fileSystem: fileSystem, settings: settings)
        let tab = second.layout.focusedPane.activeTabID
        second.setQuery("pdf", in: tab)
        first.setSearchesSubfolders(true, in: first.layout.focusedPane.activeTabID)
        #expect(!second.searchesSubfolders(in: tab), "it is under way")
        second.clearSearch(in: tab)
        second.setQuery("pdf", in: tab)
        #expect(second.searchesSubfolders(in: tab))
    }

    @Test func filtersWorkWithoutText() async {
        let browser = await makeBrowser(fileSystem: fileSystem)
        let tab = browser.layout.focusedPane.activeTabID
        browser.setSearch(SearchCriteria(kind: .spreadsheet), in: tab)
        #expect(browser.focusedNames == ["Budget 2026.xlsx"])
        browser.clearSearch(in: tab)
        #expect(browser.focusedNames.count == 6)
    }

    @Test func nothingIsAddedWhereNoOneFolderShows() async {
        let (browser, tab) = await searching("pdf")
        #expect(!browser.canAddItems)
        #expect(await browser.newFolder(undoManager: nil) == nil)
        browser.clearSearch(in: tab)
        #expect(browser.canAddItems)
    }

    @Test func aResultCanBeSelectedRenamedAndTrashed() async throws {
        let (browser, tab) = await searching("invoice 2026")
        browser.setSelection(["inv1"], in: tab)
        let invoice = try #require(browser.selectedItems.first)
        await browser.rename(invoice, to: "Invoice 2026-10.pdf", undoManager: nil)
        #expect(browser.selectedItems.map(\.name) == ["Invoice 2026-10.pdf"])
        #expect(browser.focusedNames == ["Invoice 2026-08.pdf", "Invoice 2026-10.pdf"])
        await browser.moveSelectionToTrash(undoManager: nil)
        #expect(browser.focusedNames == ["Invoice 2026-08.pdf"], "it is gone at once")
        #expect(await ended(browser, tab))
        #expect(browser.focusedNames == ["Invoice 2026-08.pdf"])
    }

    @Test func backReturnsToTheSearch() async {
        let (browser, tab) = await searching("invoice")
        browser.setSelection(["inv1"], in: tab)
        await browser.navigate(pane: 0, to: "manuals")
        #expect(browser.content(of: tab).query.isEmpty)
        #expect(browser.focusedNames == ["Heat pump manual.pdf"])
        await browser.goBack(pane: 0)
        #expect(browser.content(of: tab).query == "invoice")
        #expect(browser.content(of: tab).showsResults)
        #expect(browser.selectedItems.map(\.id) == ["inv1"])
        #expect(await ended(browser, tab))
        #expect(
            browser.focusedNames == ["Invoices", "Invoice 2026-08.pdf", "Invoice 2026-09.pdf"])
    }

    @Test func saysWhetherBackReturnsToASearch() async {
        let (browser, _) = await searching("invoice")
        #expect(!browser.backReturnsToSearch(pane: 0), "nothing lies behind it")
        await browser.navigate(pane: 0, to: "manuals")
        #expect(browser.backReturnsToSearch(pane: 0))
        await browser.navigate(pane: 0, to: "invoices")
        #expect(!browser.backReturnsToSearch(pane: 0), "a folder without a search does")
        await browser.goBack(pane: 0)
        #expect(browser.backReturnsToSearch(pane: 0))
        await browser.goBack(pane: 0)
        #expect(!browser.backReturnsToSearch(pane: 0), "the search shows again")
    }

    @Test func aFolderOpenedAnewHasNoSearch() async {
        let (browser, tab) = await searching("invoice")
        await browser.navigate(pane: 0, to: "manuals")
        await browser.navigate(pane: 0, to: "documents")
        #expect(browser.content(of: tab).query.isEmpty)
        #expect(!browser.content(of: tab).showsResults)
    }

    @Test func showsAResultInItsFolder() async throws {
        let (browser, tab) = await searching("2026-09")
        let invoice = try #require(browser.visibleItems(of: tab).first)
        await browser.showInFolder(invoice, pane: 0)
        #expect(browser.focusedFolder == "invoices")
        #expect(browser.selectedItems.map(\.id) == ["inv1"])
        #expect(browser.focusedNames.count == 2)
    }

    @Test func aResultOfTheFolderShownIsShownThereWithoutTheSearch() async throws {
        let (browser, tab) = await searching("lease")
        let lease = try #require(browser.visibleItems(of: tab).first)
        await browser.showInFolder(lease, pane: 0)
        #expect(browser.focusedFolder == "documents")
        #expect(!browser.content(of: tab).search.isActive)
        #expect(browser.selectedItems.map(\.id) == ["doc3"])
    }

    @Test func stopKeepsWhatWasFound() async {
        let (browser, tab) = await searching("pdf")
        browser.setQuery("invoice", in: tab)
        #expect(browser.content(of: tab).isSearching)
        browser.stopSearch(in: tab)
        #expect(!browser.content(of: tab).isSearching)
        #expect(browser.focusedNames == ["Invoice 2026-08.pdf", "Invoice 2026-09.pdf"])
    }

    @Test func aFileMadeInTheFolderShownIsFoundToo() async {
        let watcher = ManualFolderWatcher()
        let (browser, tab) = await searching("pdf", watcher: watcher)
        fileSystem.add(
            FileItem(
                id: "new", name: "New.pdf", kind: .file, parentID: "documents",
                volume: "ssd"))
        watcher.change("documents")
        #expect(await eventuallyOnDisk { browser.focusedNames.contains("New.pdf") })
        #expect(await ended(browser, tab))
    }

    @Test func theFolderColumnSortsOnlyResults() async {
        let (browser, tab) = await searching("pdf")
        browser.sort(by: .folder)
        #expect(browser.shownSort(of: tab, pane: 0).column == .folder)
        #expect(browser.focusedNames.first == "Lease agreement.pdf", "documents comes first")
        browser.clearSearch(in: tab)
        #expect(browser.shownSort(of: tab, pane: 0) == ItemSort())
    }

    @Test func hiddenFilesAreFoundOnceTheyShow() async {
        fileSystem.add(
            FileItem(
                id: "secret", name: ".secret.pdf", kind: .file, parentID: "manuals",
                volume: "ssd", isHidden: true))
        let (browser, tab) = await searching("secret")
        #expect(browser.focusedNames.isEmpty)
        browser.settings.showsHiddenFiles = true
        browser.followHiddenFiles(in: tab)
        #expect(await ended(browser, tab))
        #expect(browser.focusedNames == [".secret.pdf"])
    }
}
