import Foundation
import Testing
import TreewiseCore
import TreewiseModuleInterface
import TreewiseTestSupport

@testable import TreewiseUI

/// Smart Filing from a window, with one Undo, and the name a file gets there (ADR 0185).
@MainActor
@Suite struct BrowserStateSmartFilingTests {
    private let fileSystem = ChangingFileSystem()
    private let description = AddOnDescription(
        id: AddOnDescription.defaultModuleID, contentTypes: ["public.item"], neededContent: [],
        fields: [.init(name: "text", kind: .text)], defaultTemplate: "Doc {text}")

    private func makeFolder() async throws -> SmartFilingDestination {
        let parent = try await fileSystem.item(at: "documents")
        fileSystem.add(
            FileItem(
                id: "documents/Salary", name: "Salary", kind: .folder, parentID: parent.id,
                volume: parent.volume))
        return SmartFilingDestination(
            root: "documents", path: ["Salary"], isNew: false, year: nil, share: 1,
            documents: 1, documentsOfSender: 0)
    }

    private func host(_ text: String = "New") -> ScriptedModuleHost {
        ScriptedModuleHost(
            modules: [description],
            answers: [description.id: .success([["text": .text(text)]])])
    }

    @Test func filesAndTakesItBackInOneStep() async throws {
        _ = try await makeFolder()
        let browser = await makeBrowser(fileSystem: fileSystem)
        let undoManager = UndoManager()
        let items = [
            try await fileSystem.item(at: "doc1"), try await fileSystem.item(at: "doc2"),
        ]
        let moves = items.map {
            SmartFilingMove(
                item: $0, root: "documents", path: ["Salary"], name: "Filed " + $0.name)
        }
        let result = await browser.file(
            moves, resolver: ScriptedResolver(), undoManager: undoManager)
        #expect(result?.items.map(\.name) == moves.map(\.name))
        #expect(undoManager.canUndo)
        #expect(!browser.focusedNames.contains(items[0].name))
        undoManager.undo()
        #expect(
            await eventually { items.allSatisfy { browser.focusedNames.contains($0.name) } })
    }

    /// A folder filing makes gets the name settings the template gives it (ADR 0189); one
    /// with settings of its own keeps them.
    @Test func aFolderFilingMakesGetsItsTemplatesNameSettings() async throws {
        _ = try await makeFolder()
        let browser = await makeBrowser(fileSystem: fileSystem)
        let store = MemoryFolderSettings()
        let own = FolderSettings(enabledModules: [description.id], templates: [:])
        await store.save(own, forFolderAt: "documents/Salary")
        let names = FolderNameSettings(
            enabledModules: [description.id], moduleOrder: [],
            patterns: [description.id: "Payslip {text}"])
        let moves = [
            SmartFilingMove(
                item: try await fileSystem.item(at: "doc1"), root: "documents",
                path: ["2029", "Salary"], name: "doc1", nameSettings: names),
            SmartFilingMove(
                item: try await fileSystem.item(at: "doc2"), root: "documents",
                path: ["Salary"], name: "doc2", nameSettings: names),
        ]
        let result = await browser.file(
            moves, resolver: ScriptedResolver(), undoManager: nil, giving: store,
            catalog: [description.id])
        let made = try #require(result?.items.first?.parentID)
        #expect(
            await store.settings(forFolderAt: made.rawValue)
                == names.folderSettings(catalog: [description.id]))
        #expect(await store.settings(forFolderAt: "documents/Salary") == own)
    }

    @Test func nothingFiledLeavesNothingToUndo() async throws {
        let browser = await makeBrowser(fileSystem: fileSystem)
        let undoManager = UndoManager()
        let item = try await fileSystem.item(at: "doc1")
        let result = await browser.file(
            [SmartFilingMove(item: item, root: "documents", path: [], name: "a/b")],
            resolver: ScriptedResolver(), undoManager: undoManager)
        #expect(result == nil)
        #expect(browser.failure == .invalidName("a/b"))
        #expect(!undoManager.canUndo)
    }

    @Test func theNameIsByThePatternOfTheFolder() async throws {
        let folder = try await makeFolder()
        let browser = await makeBrowser(fileSystem: fileSystem)
        let item = try await fileSystem.item(at: "doc1")
        let host = host()
        host.setDerivedTemplate("Payslip {text}", for: description.id)
        let name =
            await browser.namingWhenFiled(
                [item], in: folder, host: host, store: MemoryFolderSettings()
            ).names[item.id]?.text ?? ""
        #expect(name.hasPrefix("Payslip New"))
    }

    /// The user's own default is for files they select, not for a folder without a pattern.
    @Test func aFolderWithoutAPatternKeepsTheName() async throws {
        let folder = try await makeFolder()
        let browser = await makeBrowser(fileSystem: fileSystem)
        let item = try await fileSystem.item(at: "doc1")
        let name =
            await browser.namingWhenFiled(
                [item], in: folder, host: host(), store: MemoryFolderSettings()
            ).names[item.id]?.text ?? ""
        #expect(name == item.name)
    }

    @Test func aFolderNotThereYetKeepsTheName() async throws {
        let browser = await makeBrowser(fileSystem: fileSystem)
        let item = try await fileSystem.item(at: "doc1")
        let host = host()
        host.setDerivedTemplate("Payslip {text}", for: description.id)
        let new = SmartFilingDestination(
            root: "documents", path: ["2027"], isNew: true, year: 2027, share: 1, documents: 0,
            documentsOfSender: 0)
        let name =
            await browser.namingWhenFiled(
                [item], in: new, host: host, store: MemoryFolderSettings()
            ).names[item.id]?.text ?? ""
        #expect(name == item.name)
    }

    @Test func whatWasNotFiledStaysCut() async throws {
        _ = try await makeFolder()
        let browser = await makeBrowser(fileSystem: fileSystem)
        browser.setSelection(["doc1", "doc2"], in: browser.layout.focusedPane.activeTabID)
        browser.cutSelection()
        fileSystem.refuse(["doc2"])
        let items = [
            try await fileSystem.item(at: "doc1"), try await fileSystem.item(at: "doc2"),
        ]
        await browser.file(
            items.map {
                SmartFilingMove(item: $0, root: "documents", path: ["Salary"], name: $0.name)
            }, resolver: ScriptedResolver(), undoManager: nil)
        #expect(browser.clipboard?.items.map(\.id) == ["doc2"])
    }
}
