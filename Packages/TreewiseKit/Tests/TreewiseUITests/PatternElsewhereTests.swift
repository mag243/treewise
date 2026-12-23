import Foundation
import Testing
import TreewiseCore
import TreewiseTestSupport
import TreewiseUI

/// A pattern kept in a folder is offered to the template the folder came from and to the
/// same folder in the other years, and given to those the user leaves checked (ADR 0198).
@MainActor
@Suite struct PatternElsewhereTests {
    private static let free = "patterns"
    private static func names(_ pattern: String) -> FolderNameSettings {
        FolderNameSettings(enabledModules: [free], moduleOrder: [], patterns: [free: pattern])
    }
    private static let new = names("{date} Tax {text}")
    private static let old = names("{text}")
    private static func template(_ id: String, _ names: FolderNameSettings? = nil)
        -> FolderTemplate
    {
        FolderTemplate(
            id: id, name: id,
            root: FolderTree(
                name: FolderTree.yearField, folders: [FolderTree(name: "Tax", names: names)]))
    }

    let fileSystem = ChangingFileSystem()
    let settings = MemoryFolderSettings()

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

    private func give(_ names: FolderNameSettings, to year: String) async {
        var kept = FolderSettings(enabledModules: [], templates: [:])
        kept.take(names)
        await settings.save(kept, forFolderAt: "documents/Admin/\(year)/Tax")
    }

    private func made(_ year: String, from id: String) async {
        var kept = FolderSettings(enabledModules: [], templates: [:])
        kept.remember(madeFrom: id)
        await settings.save(kept, forFolderAt: "documents/Admin/\(year)")
    }

    private func pattern(_ year: String) async -> String? {
        await settings.settings(forFolderAt: "documents/Admin/\(year)/Tax")?.keptPattern
    }

    private func offer(_ folder: FileItem, _ templates: [FolderTemplate]) async
        -> PatternElsewhereModel?
    {
        await PatternElsewhereModel.make(
            for: folder, names: Self.new, in: fileSystem, templates: templates,
            settings: settings)
    }

    @Test func offersTheTemplateAndTheYearsThatHaveTheFolder() async throws {
        let folder = try await tax()
        await made("2026", from: "household")
        let model = try #require(
            await offer(folder, [Self.template("household"), Self.template("club")]))
        #expect(model.templates.map(\.template.id) == ["household"], "not the club's")
        #expect(model.years.map(\.label) == ["2024", "2025"])
        #expect(model.checked.count == 3, "nothing there has a pattern of its own")
    }

    @Test func aYearWithItsOwnPatternIsOffAndSaysWhich() async throws {
        let folder = try await tax()
        await give(Self.old, to: "2025")
        let model = try #require(await offer(folder, []))
        #expect(model.years.map(\.pattern) == [nil, "{text}"])
        #expect(model.checked == [model.years[0].id])
    }

    @Test func aPlaceThatHasThePatternIsLeftOut() async throws {
        let folder = try await tax()
        await give(Self.new, to: "2025")
        let model = try #require(await offer(folder, []))
        #expect(model.years.map(\.label) == ["2024"])
    }

    @Test func nothingIsAskedOnceEveryPlaceHasIt() async throws {
        let folder = try await tax()
        await give(Self.new, to: "2024")
        await give(Self.new, to: "2025")
        #expect(await offer(folder, []) == nil)
    }

    @Test func nothingIsAskedWhenTheFolderHasItsTemplatesPattern() async throws {
        let folder = try await tax()
        await made("2026", from: "household")
        #expect(await offer(folder, [Self.template("household", Self.new)]) == nil)
    }

    @Test func theOneTemplateGuessedIsOnAndOneOfSeveralIsOff() async throws {
        let folder = try await tax()
        let one = try #require(await offer(folder, [Self.template("household")]))
        #expect(one.checked.contains(one.templates[0].id))
        let two = try #require(
            await offer(folder, [Self.template("household"), Self.template("club")]))
        #expect(two.templates.count == 2)
        #expect(two.templates.allSatisfy { !two.checked.contains($0.id) })
    }

    @Test func aFolderOfATemplateWithoutYearsReachesIt() async throws {
        let client = try await fileSystem.addFolder("Client A", in: "documents")
        let folder = try await fileSystem.addFolder("Invoices", in: client.id)
        var kept = FolderSettings(enabledModules: [], templates: [:])
        kept.remember(madeFrom: "client")
        await settings.save(kept, forFolderAt: client.id.rawValue)
        let template = FolderTemplate(
            id: "client", name: "Client",
            root: FolderTree(name: "{text}", folders: [FolderTree(name: "Invoices")]))
        let model = try #require(await offer(folder, [template]))
        #expect(model.templates.map(\.path) == [["Invoices"]])
        #expect(model.years.isEmpty)
    }

    @Test func givesThePatternToThePlacesCheckedAndUndoesAsOne() async throws {
        let folder = try await tax()
        await give(Self.old, to: "2025")
        await made("2026", from: "household")
        let templates = FolderTemplatesModel(
            store: MemoryFolderTemplates([Self.template("household")]))
        await templates.load()
        let model = try #require(await offer(folder, templates.templates))
        model.checked.insert(model.years[1].id)
        model.checked.remove(model.years[0].id)
        let undoManager = UndoManager()
        await model.use(templates: templates, settings: settings, undoManager: undoManager)
        func inTemplate() -> String? {
            templates.templates[0].root.folder(at: ["Tax"])?.names?.pattern
        }
        #expect(inTemplate() == Self.new.pattern)
        #expect(await pattern("2024") == nil)
        #expect(await pattern("2025") == Self.new.pattern)
        undoManager.undo()
        await model.waitForUndo()
        #expect(inTemplate() == nil)
        #expect(await pattern("2025") == "{text}")
        undoManager.redo()
        await model.waitForUndo()
        #expect(await pattern("2025") == Self.new.pattern)
    }
}
