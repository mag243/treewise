import Foundation
import Testing
import TreewiseCore
import TreewiseTestSupport
import TreewiseUI

/// After moving or copying elsewhere the user stays where they were, and is told where the
/// items went (ADR 0204).
@MainActor
@Suite struct BrowserStateTransferNoteTests {
    let fileSystem = ChangingFileSystem()
    let undoManager = UndoManager()

    private func browser() async -> BrowserState {
        await makeBrowser(fileSystem: fileSystem, at: "documents")
    }

    private func sendNotes(_ mode: TransferMode, in browser: BrowserState) async throws {
        let notes = try await fileSystem.item(at: "doc2")
        await browser.send(
            [notes], to: "projects", mode: mode, resolver: ScriptedResolver(),
            undoManager: undoManager)
    }

    @Test func aMoveSaysWhatWentWhereAndTheFolderStays() async throws {
        let browser = await browser()
        try await sendNotes(.move, in: browser)
        let note = try #require(browser.transferNote)
        #expect(note.mode == .move && note.count == 1 && note.item == "Notes.md")
        #expect(note.folder == "projects" && note.folderName == "Projects")
        #expect(browser.focusedFolder == "documents")
    }

    @Test func goingToAnotherFolderEndsTheNote() async throws {
        let browser = await browser()
        try await sendNotes(.copy, in: browser)
        #expect(browser.transferNote != nil)
        await browser.navigate(pane: 0, to: "projects")
        #expect(browser.transferNote == nil)
    }

    @Test func undoAndTheNextChangeEndTheNote() async throws {
        let browser = await browser()
        try await sendNotes(.move, in: browser)
        undoManager.undo()
        #expect(browser.transferNote == nil)
        try await sendNotes(.copy, in: browser)
        _ = await browser.newFolder(undoManager: undoManager)
        #expect(browser.transferNote == nil)
    }

    @Test func whatLandsInTheFolderShownNeedsNoNote() async throws {
        let browser = await browser()
        await browser.navigate(pane: 0, to: "projects")
        try await sendNotes(.copy, in: browser)
        #expect(browser.transferNote == nil)
    }
}
