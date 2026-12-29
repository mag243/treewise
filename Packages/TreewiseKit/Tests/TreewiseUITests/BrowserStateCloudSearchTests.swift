import Foundation
import Testing
import TreewiseCore
import TreewiseTestSupport

@testable import TreewiseUI

/// Searching a slow location through its list while Treewise changes files (ADR 0218).
@MainActor
@Suite struct BrowserStateCloudSearchTests {
    let fileSystem = ChangingFileSystem()

    private func ended(_ browser: BrowserState, _ tab: TabModel.ID) async -> Bool {
        await eventuallyOnDisk { !browser.content(of: tab).isSearching }
    }

    private func cloudSearch(_ text: String, gate: Gate = Gate()) async -> (
        BrowserState, TabModel.ID
    ) {
        let browser = await makeBrowser(fileSystem: fileSystem)
        let catalog = FolderCatalog(root: "documents", interval: .zero) { [fileSystem] folder in
            while await gate.isShut { try await Task.sleep(for: .milliseconds(5)) }
            return try await fileSystem.contents(of: folder)
        }
        browser.catalogs = FolderCatalogs([catalog]) { _, _ in true }
        let tab = browser.layout.focusedPane.activeTabID
        browser.setSearchesSubfolders(true, in: tab)
        browser.setQuery(text, in: tab)
        #expect(await ended(browser, tab))
        return (browser, tab)
    }

    @Test func undoPutsAFileBackInACloudSearch() async throws {
        let (browser, tab) = await cloudSearch("invoice 2026")
        browser.setSelection(["inv1"], in: tab)
        let undoManager = UndoManager()
        undoManager.groupsByEvent = false
        undoManager.beginUndoGrouping()
        await browser.moveSelectionToTrash(undoManager: undoManager)
        undoManager.endUndoGrouping()
        #expect(await ended(browser, tab))
        #expect(browser.focusedNames == ["Invoice 2026-08.pdf"])
        undoManager.undo()
        await UndoQueue.of(undoManager).run {}.value
        try await Task.sleep(for: .milliseconds(500))
        #expect(await ended(browser, tab))
        #expect(browser.focusedNames == ["Invoice 2026-08.pdf", "Invoice 2026-09.pdf"])
    }

    @Test func aTrashedResultStaysAwayBeforeTheProviderAnswers() async throws {
        let gate = Gate()
        let (browser, tab) = await cloudSearch("invoice 2026", gate: gate)
        browser.setSelection(["inv1"], in: tab)
        await gate.set(true)
        await browser.moveSelectionToTrash(undoManager: nil)
        try await Task.sleep(for: .milliseconds(500))
        #expect(browser.focusedNames == ["Invoice 2026-08.pdf"])
        await gate.set(false)
        #expect(await ended(browser, tab))
    }

    @Test func aRenamedFolderIsFoundUnderItsNewName() async throws {
        let (browser, tab) = await cloudSearch("invoices")
        let folder = try await fileSystem.item(at: "invoices")
        await browser.rename(folder, to: "Bills", undoManager: nil)
        browser.setQuery("bills", in: tab)
        #expect(await ended(browser, tab))
        #expect(browser.focusedNames == ["Bills"])
    }

    /// The folder was still being read as the user left it and moved a file into it.
    @Test func aSlowOpeningDoesNotTakeAMoveBack() async throws {
        let (browser, tab) = await cloudSearch("heat pump")
        browser.clearSearch(in: tab)
        fileSystem.holdNextListing()
        let opening = Task { await browser.navigate(pane: 0, to: "invoices") }
        while fileSystem.heldListingCount == 0 { await Task.yield() }
        await browser.navigate(pane: 0, to: "manuals")
        browser.setSelection(["man1"], in: tab)
        await browser.drop(
            browser.selectedItems, onto: try await fileSystem.item(at: "invoices"), modifiers: [],
            resolver: ScriptedResolver(), undoManager: nil)
        #expect(try await fileSystem.item(at: "man1").parentID == "invoices")
        fileSystem.releaseListings()
        await opening.value

        await browser.navigate(pane: 0, to: "documents")
        browser.setQuery("heat pump", in: tab)
        #expect(await ended(browser, tab))
        #expect(browser.focusedNames == ["Heat pump manual.pdf"])
    }
}

/// Holds the readings of a folder while it is shut.
private actor Gate {
    var isShut = false
    func set(_ shut: Bool) { isShut = shut }
}
