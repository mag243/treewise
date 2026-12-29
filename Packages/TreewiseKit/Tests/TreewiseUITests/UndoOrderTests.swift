import Foundation
import Testing
import TreewiseCore
import TreewiseTestSupport

@testable import TreewiseUI

/// Undo pressed again before the step before it has ended.
@MainActor
@Suite struct UndoOrderTests {
    let fileSystem = ChangingFileSystem()
    let undoManager = UndoManager()

    private func name(of id: FileItem.ID) async throws -> String {
        try await fileSystem.item(at: id).name
    }

    /// Renames Notes.md twice.
    private func renameTwice(in browser: BrowserState) async throws {
        // Each action is an undo step of its own, as each event is in the app.
        undoManager.groupsByEvent = false
        for name in ["Second.md", "Third.md"] {
            undoManager.beginUndoGrouping()
            await browser.rename(
                try await fileSystem.item(at: "doc2"), to: name, undoManager: undoManager)
            undoManager.endUndoGrouping()
        }
        #expect(try await name(of: "doc2") == "Third.md")
    }

    @Test func undoesOneStepAfterAnother() async throws {
        let browser = await makeBrowser(fileSystem: fileSystem)
        try await renameTwice(in: browser)
        let started = fileSystem.changesStarted
        fileSystem.holdChanges()

        undoManager.undo()
        undoManager.undo()
        #expect(await eventually { fileSystem.changesStarted == started + 1 })
        for _ in 0..<100 { await Task.yield() }
        #expect(fileSystem.changesStarted == started + 1, "the second waits for the first")

        fileSystem.letOneChangePass()
        #expect(await eventually { fileSystem.changesStarted == started + 2 })
        #expect(try await name(of: "doc2") == "Second.md")
        fileSystem.releaseChanges()
        await UndoQueue.of(undoManager).run {}.value
        #expect(try await name(of: "doc2") == "Notes.md")
        #expect(browser.failure == nil)
    }

    @Test func redoneAtOnceItWaitsForTheUndo() async throws {
        let browser = await makeBrowser(fileSystem: fileSystem)
        try await renameTwice(in: browser)
        undoManager.undo()
        undoManager.undo()
        undoManager.redo()
        await UndoQueue.of(undoManager).run {}.value
        #expect(try await name(of: "doc2") == "Second.md")
    }
}
