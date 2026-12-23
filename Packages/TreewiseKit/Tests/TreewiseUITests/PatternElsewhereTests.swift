import Foundation
import Testing
import TreewiseCore
import TreewiseTestSupport

@testable import TreewiseUI

/// A changed pattern of a folder is saved to its template, or, for a folder that came from
/// none, to the same folder in the other years (ADR 0198).
@MainActor
@Suite struct PatternElsewhereTests {
    private static let free = "patterns"
    private static func names(_ pattern: String) -> FolderNameSettings {
        FolderNameSettings(enabledModules: [free], moduleOrder: [], patterns: [free: pattern])
    }
    private static let new = names("{date} Tax {text}")
    private static let household = FolderTemplate(
        id: "household", name: "Household",
        root: FolderTree(
            name: FolderTree.yearField, folders: [FolderTree(name: "Tax", names: names("{seq}"))]))

    let fileSystem = ChangingFileSystem()
    let settings = MemoryFolderSettings()
    let templates = FolderTemplatesModel(store: MemoryFolderTemplates([household]))
    let undoManager = UndoManager()

    /// `Tax` in 2024, 2025 and 2026, and a 2023 without it.
    private func tax() async throws -> FileItem {
        let admin = try await fileSystem.addFolder("Admin", in: "documents")
        try await fileSystem.addFolder("2023", in: admin.id)
        for year in ["2024", "2025", "2026"] {
            let folder = try await fileSystem.addFolder(year, in: admin.id)
            try await fileSystem.addFolder("Tax", in: folder.id)
        }
        return try await fileSystem.item(at: "documents/Admin/2026/Tax")
    }

    private func give(_ pattern: String, to year: String) async {
        var kept = FolderSettings(enabledModules: [], templates: [:])
        kept.take(Self.names(pattern))
        await settings.save(kept, forFolderAt: "documents/Admin/\(year)/Tax")
    }

    private func pattern(_ year: String) async -> String? {
        await settings.settings(
            of: FileItem.ID("documents/Admin/\(year)/Tax"), following: templates.templates
        ).settings?.keptPattern
    }

    private func years(_ folder: FileItem) async -> PatternElsewhereModel? {
        await PatternElsewhereModel.make(
            for: folder, names: Self.new, in: fileSystem, templates: [], settings: settings)
    }

    @Test func offersTheYearsThatHaveTheFolder() async throws {
        let model = try #require(await years(try await tax()))
        #expect(model.years.map(\.label) == ["2024", "2025"])
        #expect(model.checked.count == 2, "neither has a pattern")
    }

    @Test func aYearWithItsOwnPatternIsOffAndSaysWhich() async throws {
        let folder = try await tax()
        await give("{text}", to: "2025")
        let model = try #require(await years(folder))
        #expect(model.years.map(\.pattern) == [nil, "{text}"])
        #expect(model.checked == [model.years[0].id])
    }

    @Test func aYearThatHasThePatternIsLeftOut() async throws {
        let folder = try await tax()
        await give("{date} Tax {text}", to: "2025")
        #expect(await years(folder)?.years.map(\.label) == ["2024"])
        await give("{date} Tax {text}", to: "2024")
        #expect(await years(folder) == nil, "nothing is left to ask")
    }

    @Test func givesThePatternToTheYearsCheckedAndUndoesAsOne() async throws {
        let folder = try await tax()
        await give("{text}", to: "2025")
        let model = try #require(await years(folder))
        model.checked = [model.years[1].id]
        await model.save(settings: settings, undoManager: undoManager)
        #expect(await pattern("2024") == nil)
        #expect(await pattern("2025") == Self.new.pattern)
        undoManager.undo()
        await model.waitForUndo()
        #expect(await pattern("2025") == "{text}")
        undoManager.redo()
        await model.waitForUndo()
        #expect(await pattern("2025") == Self.new.pattern)
    }

    @Test func savingToTheTemplateReachesTheFoldersThatFollow() async throws {
        let folder = try await tax()
        for year in ["2024", "2025", "2026"] {
            var kept = FolderSettings(enabledModules: [], templates: [:])
            kept.remember(madeFrom: "household")
            await settings.save(kept, forFolderAt: "documents/Admin/\(year)")
        }
        await give("{text}", to: "2024")
        await give("{date}", to: "2026")
        await templates.load()
        let place = try #require(
            await settings.template(of: folder.id, among: templates.templates))
        let fileSystem = fileSystem
        let found = await settings.folders(
            madeFrom: "household", at: place.path, following: templates.templates,
            isThere: { await (try? fileSystem.item(at: $0)) != nil })
        let model = SaveToTemplateModel(folder: folder, names: Self.new, at: place, among: found)
        #expect(model.following == ["documents/Admin/2025/Tax"])
        #expect(model.own == ["documents/Admin/2024/Tax"])
        await model.save(templates: templates, settings: settings, undoManager: undoManager)
        #expect(await pattern("2026") == Self.new.pattern)
        #expect(await pattern("2025") == Self.new.pattern)
        #expect(await pattern("2024") == "{text}", "it keeps its own")
        #expect(
            await settings.settings(forFolderAt: folder.id.rawValue)?.keptPattern == nil,
            "it follows, without a copy")
        undoManager.undo()
        await model.waitForUndo()
        #expect(await pattern("2025") == "{seq}")
        #expect(await pattern("2026") == "{date}")
    }
}
