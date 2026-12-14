import Foundation
import Testing
import TreewiseCore
import TreewiseTestSupport
import TreewiseUI

/// A name typed or pasted over two lines goes on disk on one (ADR 0018).
@MainActor
@Suite struct BrowserStateOneLineNameTests {
    let fileSystem = ChangingFileSystem()

    @Test func renamesToANamePastedOverTwoLinesOnOneLine() async throws {
        let browser = await makeBrowser(fileSystem: fileSystem, at: "desktop")
        let todo = try await fileSystem.item(at: "d2")

        await browser.rename(todo, to: "to do\nsoon.txt", undoManager: nil)

        let names = try await fileSystem.itemsByName(in: "desktop").keys
        #expect(names.contains("to do soon.txt"))
        #expect(browser.failure == nil)
    }

    @Test func makesAFolderNamedOverTwoLinesOnOneLine() async throws {
        let browser = await makeBrowser(fileSystem: fileSystem, at: "desktop")

        let made = await browser.newFolder(named: "Receipts\n2026", undoManager: nil)

        #expect(made?.name == "Receipts 2026")
    }
}
