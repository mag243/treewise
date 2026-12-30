import Testing
import TreewiseCore
import TreewiseTestSupport

@testable import TreewiseUI

/// Waiting for a window's transfers, as an app that leaves the front does.
@MainActor
@Suite struct BrowserStateTransfersEndedTests {
    private let fileSystem = ChangingFileSystem()

    /// The iPad asks the system for time in the background until then.
    @Test func tellsWhenTheTransfersUnderWayAndThoseWaitingEnded() async throws {
        let browser = await makeBrowser(fileSystem: fileSystem, at: "projects")
        await browser.transfersEnded()
        #expect(!browser.isTransferring)
        fileSystem.holdChanges()
        for id: FileItem.ID in ["doc1", "doc2"] {
            let item = try await fileSystem.item(at: id)
            Task {
                await browser.pasteItems([item], resolver: ScriptedResolver(), undoManager: nil)
            }
        }
        #expect(await eventually { fileSystem.changesStarted == 1 })
        #expect(browser.isTransferring)

        let ended = Task { await browser.transfersEnded() }
        fileSystem.releaseChanges()
        await ended.value

        #expect(fileSystem.changesStarted == 2, "the one that waited too")
        #expect(!browser.isTransferring)
    }
}
