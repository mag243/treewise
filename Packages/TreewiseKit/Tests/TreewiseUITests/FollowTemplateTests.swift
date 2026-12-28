import Foundation
import Testing
import TreewiseCore
import TreewiseTestSupport

@testable import TreewiseUI

/// Existing folders follow a template when the user says so (ADR 0199).
@MainActor
@Suite struct FollowTemplateTests {
    private static let free = "patterns"
    private static func names(_ pattern: String) -> FolderNameSettings {
        FolderNameSettings(enabledModules: [free], moduleOrder: [], patterns: [free: pattern])
    }
    private static let household = FolderTemplate(
        id: "household", name: "Household",
        root: FolderTree(
            name: FolderTree.yearField,
            folders: [FolderTree(name: "Bank"), FolderTree(name: "Tax", names: names("{seq}"))]))

    let fileSystem = ChangingFileSystem()
    let settings = MemoryFolderSettings()
    let undoManager = UndoManager()
    private var links: TemplateLinks {
        TemplateLinks(fileSystem: fileSystem, settings: settings, templates: [Self.household])
    }

    /// 2023 without Tax, and 2024 to 2026 with both folders, beside a folder of photos.
    private func year(_ name: String = "2026") async throws -> FileItem {
        let admin = try await fileSystem.addFolder("Admin", in: "documents")
        try await fileSystem.addFolder("Photos", in: admin.id)
        for year in ["2023", "2024", "2025", "2026"] {
            let folder = try await fileSystem.addFolder(year, in: admin.id)
            try await fileSystem.addFolder("Bank", in: folder.id)
            if year != "2023" { try await fileSystem.addFolder("Tax", in: folder.id) }
        }
        return try await fileSystem.item(at: FileItem.ID("documents/Admin/\(name)"))
    }

    private func own(_ pattern: String, in year: String) async {
        var kept = FolderSettings(enabledModules: [], templates: [:])
        kept.take(Self.names(pattern))
        await settings.save(kept, forFolderAt: "documents/Admin/\(year)/Tax")
    }

    private func link(_ year: String, to id: String) async {
        var kept = FolderSettings(enabledModules: [], templates: [:])
        kept.remember(madeFrom: id)
        await settings.save(kept, forFolderAt: "documents/Admin/\(year)")
    }

    private func madeFrom(_ year: String) async -> [String] {
        await settings.settings(forFolderAt: "documents/Admin/\(year)")?.madeFrom ?? []
    }

    private func pattern(_ year: String, _ templates: [FolderTemplate] = [household]) async
        -> String?
    {
        await settings.settings(
            of: FileItem.ID("documents/Admin/\(year)/Tax"), following: templates
        ).settings?.keptPattern
    }

    private func model(_ folder: FileItem) async throws -> FollowTemplateModel {
        try #require(
            await FollowTemplateModel.make(
                for: folder, template: Self.household, links: links))
    }

    @Test func saysWhatFollowingChangesAndWhatTheFolderLacks() async throws {
        let model = try await model(try await year("2023"))
        #expect(model.question == "Let “2023” follow “Household”?")
        #expect(
            model.notes == [
                "When the template’s patterns change, this folder changes along.",
                "It does not have “Tax”. No folder is created.",
            ])
    }

    @Test func saysWhichFoldersKeepTheirOwnPattern() async throws {
        let folder = try await year()
        await own("{date}", in: "2026")
        await own("{date}", in: "2025")
        let model = try await model(folder)
        #expect(
            model.notes == [
                "Own pattern stays: “Tax”. "
                    + "When the template’s patterns change, this folder changes along."
            ])
        #expect(
            model.beside.places.map(\.note) == [nil, "Own pattern stays: “Tax”"])
    }

    @Test func listsTheFoldersBesideItThatFitAndFollowNone() async throws {
        let folder = try await year()
        await link("2025", to: "household")
        let model = try await model(folder)
        #expect(model.beside.places.map(\.name) == ["2024"])
        #expect(model.beside.checked.isEmpty, "none is checked until the user does")
        #expect(model.lacking.isEmpty)
    }

    @Test func aLinkToATemplateThatIsGoneCountsAsNone() async throws {
        let folder = try await year()
        await link("2025", to: "deleted")
        #expect(try await model(folder).beside.places.map(\.name) == ["2024", "2025"])
    }

    @Test func saysWhichFoldersKeepTheirOwnAndWhatIsLacking() async throws {
        let folder = try await year("2023")
        await own("{text}", in: "2024")
        let model = try await model(folder)
        #expect(model.lacking == [["Tax"]])
        #expect(model.beside.places.first { $0.name == "2024" }?.keepingOwn == ["Tax"])
        #expect(model.beside.places.first { $0.name == "2025" }?.keepingOwn == [])
    }

    @Test func oneCheckboxChecksThemAll() async throws {
        let beside = try await model(try await year()).beside
        #expect(beside.all == .none)
        beside.setAll(true)
        #expect(beside.all == .every && beside.checked.count == 2)
        beside.checked.removeFirst()
        #expect(beside.all == .some)
        beside.setAll(false)
        #expect(beside.checked.isEmpty)
    }

    @Test func linksThoseCheckedAndUndoesAsOne() async throws {
        let model = try await model(try await year())
        await own("{text}", in: "2024")
        model.beside.setAll(true)
        await model.follow(settings: settings, undoManager: undoManager)
        #expect(await pattern("2026") == "{seq}")
        #expect(await pattern("2025") == "{seq}")
        #expect(await pattern("2024") == "{text}")
        #expect(await madeFrom("2023").isEmpty)
        undoManager.undo()
        await model.waitForUndo()
        for year in ["2024", "2025", "2026"] { #expect(await madeFrom(year).isEmpty) }
        #expect(await pattern("2025") == nil)
        #expect(await pattern("2024") == "{text}")
    }

    @Test func aFolderThatStopsFollowingKeepsItsPatterns() async throws {
        let folder = try await year()
        await link("2026", to: "household")
        let undo = SettingsUndo()
        await FollowTemplateModel.stop(
            folder.id, following: Self.household, links: links, undo: undo, undoManager: undoManager
        )
        #expect(await madeFrom("2026").isEmpty)
        #expect(await pattern("2026") == "{seq}")
        undoManager.undo()
        await undo.wait()
        #expect(await madeFrom("2026") == ["household"])
        #expect(
            await settings.settings(forFolderAt: "documents/Admin/2026/Tax")?.keptPattern == nil,
            "it follows again, without a copy")
    }
}
