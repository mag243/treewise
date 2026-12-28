import Foundation
import Testing
import TreewiseCore
import TreewiseTestSupport

@testable import TreewiseUI

/// Undo works after the sheet or window that made the change is gone: an undo manager keeps
/// no target itself.
@MainActor
@Suite struct UndoLifetimeTests {
    let fileSystem = ChangingFileSystem()

    @Test func theUndoStaysAsLongAsTheManagerHoldsItsStep() async {
        let manager = UndoManager()
        var undo: SettingsUndo? = SettingsUndo()
        weak let kept = undo
        undo?.register(UndoAlongside(undo: {}, redo: {}), named: "Follow Template", manager)
        undo = nil
        #expect(kept != nil)
        manager.removeAllActions()
        #expect(kept == nil, "and no longer")
    }

    /// Undo is shared by all windows (ADR 0037), so it outlives the one the move was made in.
    @Test func undoesAMoveAfterItsWindowClosed() async throws {
        let undoManager = UndoManager()
        let notes = try await fileSystem.item(at: "doc2")
        let projects = try await fileSystem.item(at: "projects")
        weak var closed: BrowserState?
        do {
            let browser = await makeBrowser(fileSystem: fileSystem)
            await browser.drop(
                [notes], onto: projects, modifiers: [], resolver: ScriptedResolver(),
                undoManager: undoManager)
            browser.stop()
            closed = browser
        }
        // Without it, Undo would reach freed memory: an undo manager keeps no target alive.
        for _ in 0..<100 { await Task.yield() }
        try #require(closed != nil)

        undoManager.undo()

        let other = await makeBrowser(fileSystem: fileSystem)
        #expect(await eventually { !undoManager.canUndo && undoManager.canRedo })
        await other.refresh(pane: 0)
        #expect(await eventually { other.focusedNames.contains("Notes.md") })
    }
}
