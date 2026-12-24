import Testing
import TreewiseCore
import TreewiseTestSupport
import TreewiseUI

/// The folders a window showed last, for Go to Folder (ADR 0205), kept in this Mac's settings.
@MainActor
@Suite struct BrowserStateRecentFoldersTests {
    let fileSystem = ChangingFileSystem()
    let settings = BrowserSettings(store: MemorySettingsStore())

    private func browser() async -> BrowserState {
        await makeBrowser(fileSystem: fileSystem, at: "documents", settings: settings)
    }

    @Test func eachFolderShownBecomesTheMostRecent() async {
        let browser = await browser()
        await browser.navigate(pane: 0, to: "projects")
        #expect(settings.recentFolders.folders.prefix(2) == ["projects", "documents"])
        await browser.goBack(pane: 0)
        #expect(settings.recentFolders.folders.prefix(2) == ["documents", "projects"])
    }

    @Test func aFolderThatCannotBeReadIsNotRecent() async {
        let browser = await browser()
        await browser.navigate(pane: 0, to: "gone")
        #expect(!settings.recentFolders.folders.contains("gone"))
    }

    @Test func readingAFolderAgainLeavesTheOrder() async {
        let browser = await browser()
        settings.recentFolders = RecentFolders(folders: ["projects", "documents"])
        await browser.refresh(pane: 0)
        #expect(settings.recentFolders.folders == ["projects", "documents"])
    }

    @Test func theRecentFoldersAreKeptForTheNextStartUntilCleared() {
        let store = MemorySettingsStore()
        BrowserSettings(store: store).recentFolders = RecentFolders(folders: ["projects", "a"])
        #expect(BrowserSettings(store: store).recentFolders.folders == ["projects", "a"])
        BrowserSettings(store: store).recentFolders.clear()
        #expect(BrowserSettings(store: store).recentFolders.folders.isEmpty)
        #expect(store.setting("recentFolders") == nil)
    }
}
