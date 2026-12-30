import Foundation
import Testing
import TreewiseCore
import TreewiseTestSupport

@testable import TreewiseUI

/// Emptying the clipboard without pasting, as the iPhone's paste bar does (ADR 0132).
@MainActor
@Suite struct BrowserStateClipboardTests {
    private let fileSystem = ChangingFileSystem()

    @Test func emptyingTheClipboardShowsCutItemsUndimmedInEveryWindow() async {
        let clipboard = SharedClipboard()
        let left = BrowserState(
            fileSystem: Fixture.standard, watcher: ManualFolderWatcher(),
            startFolder: "documents", clipboard: clipboard)
        let right = BrowserState(
            fileSystem: Fixture.standard, watcher: ManualFolderWatcher(),
            startFolder: "projects", clipboard: clipboard)
        await left.start()
        await right.start()
        left.setSelection(["doc2"], in: left.layout.focusedPane.activeTabID)
        left.cutSelection()

        right.emptyClipboard()

        #expect(left.clipboard == nil)
        #expect(left.clipboard?.isCut("doc2") != true, "shown undimmed")
    }

    @Test func stoppingAtTheFirstNameKeepsWhatWasCutAndLeavesNoUndo() async throws {
        let undoManager = UndoManager()
        let notes = try await fileSystem.item(at: "doc2")
        _ = try await fileSystem.copy(notes, into: "projects", as: "Notes.md")
        let browser = await makeBrowser(fileSystem: fileSystem, at: "documents")
        browser.setSelection(["doc2"], in: browser.layout.focusedPane.activeTabID)
        browser.cutSelection()
        await browser.navigate(pane: 0, to: "projects")
        await browser.paste(resolver: ScriptedResolver(.stop), undoManager: undoManager)
        #expect(browser.clipboard?.isCut("doc2") == true)
        #expect(!undoManager.canUndo)
    }

    @Test func pastingAgainDuringTheMoveAsksNothing() async throws {
        let browser = await makeBrowser(fileSystem: fileSystem, at: "documents")
        browser.setSelection(["doc2"], in: browser.layout.focusedPane.activeTabID)
        browser.cutSelection()
        await browser.navigate(pane: 0, to: "projects")
        fileSystem.holdChanges()
        let first = Task {
            await browser.paste(resolver: ScriptedResolver(), undoManager: nil)
        }
        #expect(await eventually { fileSystem.changesStarted == 1 })
        let resolver = CountingResolver()
        let second = Task { await browser.paste(resolver: resolver, undoManager: nil) }
        for _ in 0..<100 { await Task.yield() }
        fileSystem.releaseChanges()
        await first.value
        await second.value
        #expect(await resolver.timesAsked == 0)
        #expect(fileSystem.changesStarted == 1)
        #expect(browser.focusedNames.filter { $0.hasPrefix("Notes") } == ["Notes.md"])
    }

    @Test func whatIsCopiedDuringAMoveStaysOnTheClipboard() async throws {
        let browser = await makeBrowser(fileSystem: fileSystem, at: "documents")
        browser.setSelection(["doc2"], in: browser.layout.focusedPane.activeTabID)
        browser.cutSelection()
        let other = await makeBrowser(fileSystem: fileSystem, at: "projects")
        other.clipboard = browser.clipboard
        fileSystem.holdChanges()
        let pasting = Task { await other.paste(resolver: ScriptedResolver(), undoManager: nil) }
        #expect(await eventually { fileSystem.changesStarted == 1 })
        let budget = ClipboardModel(items: [try await fileSystem.item(at: "doc1")], mode: .copy)
        other.clipboard = budget
        fileSystem.releaseChanges()
        await pasting.value
        #expect(other.clipboard == budget)
    }
}

/// Counts how often it is asked, and stops.
private actor CountingResolver: ConflictResolving {
    private(set) var timesAsked = 0

    func decide(existing: FileItem, incoming: FileItem) async -> ConflictDecision {
        timesAsked += 1
        return .stop
    }
}
