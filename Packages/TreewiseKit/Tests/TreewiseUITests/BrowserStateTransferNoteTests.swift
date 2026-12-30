import Foundation
import Testing
import TreewiseCore
import TreewiseTestSupport

@testable import TreewiseUI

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

    @Test func undoOfTheNoteTakesBackTheMove() async throws {
        let browser = await browser()
        try await sendNotes(.move, in: browser)
        let step = try #require(browser.transferStep)
        #expect(step.isNext)
        step.undo()
        await UndoQueue.of(undoManager).run {}.value
        #expect(try await fileSystem.item(at: "doc2").parentID == "documents")
        #expect(!step.isNext)
    }

    /// All windows share one history, so what another window does comes on top.
    @Test func whatAnotherWindowDoesEndsTheUndoOfTheNote() async throws {
        let browser = await browser()
        let other = await makeBrowser(fileSystem: fileSystem, at: "documents")
        try await sendNotes(.move, in: browser)
        let step = try #require(browser.transferStep)
        _ = await other.newFolder(undoManager: undoManager)

        #expect(browser.transferNote != nil, "where it went stays said")
        #expect(!step.isNext)
        step.undo()
        await UndoQueue.of(undoManager).run {}.value
        #expect(try await fileSystem.item(at: "doc2").parentID == "projects")
    }

    @Test func aSettingChangedLaterEndsTheUndoOfTheNote() async throws {
        let browser = await browser()
        try await sendNotes(.move, in: browser)
        let step = try #require(browser.transferStep)
        SettingsUndo().register(
            UndoAlongside(undo: {}, redo: {}), named: "Save to Template", undoManager)
        #expect(!step.isNext)
    }

    /// The other window's step comes while the folders of this one are still read.
    @Test func undoOfTheNoteIsNotTheStepMadeMeanwhile() async throws {
        let browser = await browser()
        let other = await makeBrowser(fileSystem: fileSystem, at: "documents")
        fileSystem.holdChanges()
        let sending = Task { try await sendNotes(.move, in: browser) }
        #expect(await eventually { fileSystem.changesStarted == 1 })
        fileSystem.holdNextListing()
        fileSystem.releaseChanges()
        #expect(await eventually { fileSystem.heldListingCount == 1 })
        browser.registerUndo(
            Task { .none }, name: "Another", undoManager: undoManager)
        _ = other
        fileSystem.releaseListings()
        try await sending.value
        #expect(browser.transferStep?.isNext == false)
    }
}
