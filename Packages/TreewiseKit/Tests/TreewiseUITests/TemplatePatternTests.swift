import Foundation
import Testing
import TreewiseCore
import TreewiseFileNamePatternsModule
import TreewiseFileSystem
import TreewiseModuleInterface
import TreewiseTestSupport

@testable import TreewiseUI

/// Suggest Names follows the pattern of the folder's template, asks before another is kept,
/// saves one to the template and goes back to it (ADR 0198).
@MainActor
@Suite struct TemplatePatternTests {
    private static let patterns = "me.m-domain.treewise.file-name-patterns"
    private static let inTemplate = "{date:yyyy-MM-dd} {text}"
    private static let scans = 6
    private let root: TempDirectory
    private let host = InProcessModuleHost(modules: [FileNamePatternsModule()])
    private let store = MemoryFolderSettings()

    init() throws {
        root = try TempDirectory()
        try root.makeFolder("2026/Papers")
        for number in 0..<Self.scans {
            try root.makeFile("2026/Papers/Scan \(number).txt", contents: "Scan")
        }
    }

    private static func template(_ name: String) -> FolderTemplate {
        FolderTemplate(
            id: name, name: name,
            root: FolderTree(
                name: FolderTree.yearField,
                folders: [
                    FolderTree(
                        name: "Papers",
                        names: FolderNameSettings(
                            enabledModules: [patterns], moduleOrder: [],
                            patterns: [patterns: inTemplate]))
                ]))
    }

    private func review(
        templates: [FolderTemplate], keptIn kept: (any FolderSettingsStoring)? = nil
    ) async throws -> NameReviewModel {
        let runner = FileOperationRunner(
            locations: .init(
                home: root.url, applications: root.url("Applications"), mountedVolumes: { [] }))
        let papers = FileItem.ID(root.url("2026/Papers").path)
        let browser = await makeBrowser(fileSystem: runner, at: papers)
        browser.folderTemplates = MemoryFolderTemplates(templates)
        let folder = try await LocalFileSystem().item(at: papers)
        let review = try #require(
            await browser.makeNameReview(of: [], in: folder, host: host, store: kept ?? store))
        await review.start()
        await review.waitUntilRead()
        return review
    }

    private func link(to id: String) async {
        var kept = FolderSettings(enabledModules: [], templates: [:])
        kept.remember(madeFrom: id)
        await store.save(kept, forFolderAt: root.url("2026").path)
    }

    private func asks(_ review: NameReviewModel) async -> Bool {
        await review.patternQuestion() != nil
    }

    private var own: String? {
        get async {
            await store.settings(forFolderAt: root.url("2026/Papers").path)?.keptPattern
        }
    }

    @Test func aLinkedFolderOpensWithTheTemplatesPattern() async throws {
        await link(to: "Household")
        let review = try await review(templates: [Self.template("Household")])
        #expect(review.modules.first?.templateText == Self.inTemplate)
        #expect(review.followedTemplateName(for: Self.patterns) == "Household")
        #expect(!review.offersKeepingSettings, "nothing changed")
        #expect(await asks(review) == false)
        await review.keepSettings()
        #expect(await own == nil, "the pattern stays the template's")
    }

    @Test func anotherPatternAsksForTheTemplateAndIsOwnWhenKept() async throws {
        await link(to: "Household")
        let review = try await review(templates: [Self.template("Household")])
        await review.setTemplate(Self.patterns, to: "{text}")
        guard case .template(let question) = await review.patternQuestion() else {
            Issue.record("the template is asked about")
            return
        }
        #expect(question.templateName == "Household")
        #expect(question.names.pattern == "{text}")
        await review.keepSettings()
        #expect(await own == "{text}")
        #expect(review.followedTemplateName(for: Self.patterns) == nil)
        #expect(await asks(review) == false, "the same pattern asks nothing again")
    }

    @Test func aFolderLinkedOnDiskAsksForTheTemplateAndNotForOtherYears() async throws {
        try root.makeFolder("2025/Papers")
        try root.makeFolder("private")
        let onDisk = FolderSettingsStore(directory: root.url("private"))
        for year in ["2025", "2026"] {
            var kept = FolderSettings(enabledModules: [], templates: [:])
            kept.remember(madeFrom: "Household")
            await onDisk.save(kept, forFolderAt: root.url(year).path)
        }
        let review = try await review(templates: [Self.template("Household")], keptIn: onDisk)
        await review.setTemplate(Self.patterns, to: "{text}")
        guard case .template(let question) = await review.patternQuestion() else {
            Issue.record("the template is asked about")
            return
        }
        #expect(question.following.map(\.rawValue) == [root.url("2025/Papers").path])
    }

    @Test func goesBackToTheTemplatesPattern() async throws {
        await link(to: "Household")
        let first = try await review(templates: [Self.template("Household")])
        await first.setTemplate(Self.patterns, to: "{text}")
        await first.keepSettings()
        let review = try await review(templates: [Self.template("Household")])
        #expect(
            review.templatePattern(for: Self.patterns)
                == TemplatePattern(templateName: "Household", text: Self.inTemplate))
        await review.useTemplatePattern(for: Self.patterns)
        #expect(review.templatePattern(for: Self.patterns) == nil, "it has it already")
        #expect(review.offersKeepingSettings, "kept as any other change")
        #expect(await asks(review) == false, "going back asks nothing")
        await review.keepSettings()
        #expect(await own == nil)
    }

    @Test func savesToTheTemplateFromTheMenu() async throws {
        await link(to: "Household")
        let templates = FolderTemplatesModel(
            store: MemoryFolderTemplates([Self.template("Household")]))
        await templates.load()
        let review = try await review(templates: templates.templates)
        #expect(review.templateToSaveTo(for: Self.patterns) == nil, "it is there already")
        await review.setTemplate(Self.patterns, to: "{text}")
        #expect(review.templateToSaveTo(for: Self.patterns) == "Household")
        await review.savePatternToTemplate(
            for: Self.patterns, templates: templates, undoManager: nil)
        #expect(
            templates.templates[0].root.folder(at: ["Papers"])?.names?.pattern == "{text}")
        #expect(review.followedTemplateName(for: Self.patterns) == "Household")
        #expect(!review.offersKeepingSettings)
        #expect(await own == nil)
    }

    @Test func aFolderNotLinkedKnowsNoTemplate() async throws {
        let review = try await review(templates: [Self.template("Household")])
        #expect(review.templatePattern(for: Self.patterns) == nil)
        #expect(review.templateToSaveTo(for: Self.patterns) == nil)
    }
}

/// A folder's pattern edited in the template itself (ADR 0198).
@MainActor
@Suite struct TemplatePatternEditingTests {
    private func model(_ names: FolderNameSettings?) async -> FolderTemplatesModel {
        let tree = FolderTree(name: "{year}", folders: [FolderTree(name: "Tax", names: names)])
        let model = FolderTemplatesModel(
            store: MemoryFolderTemplates([FolderTemplate(id: "t", name: "T", root: tree)]))
        await model.load()
        return model
    }

    private func names(_ model: FolderTemplatesModel) -> FolderNameSettings? {
        model.templates[0].root.folder(at: ["Tax"])?.names
    }

    @Test func changesThePatternOfTheAddOnThatShows() async {
        let model = await model(
            FolderNameSettings(
                enabledModules: ["a", "b"], moduleOrder: ["b", "a"], patterns: ["b": "{text}"]))
        await model.setPattern(
            " {date} Tax ", at: ["Tax"], of: "t", newAddOn: "new", undoManager: nil)
        #expect(names(model)?.patterns == ["b": "{date} Tax"])
        #expect(names(model)?.enabledModules == ["a", "b"])
        #expect(names(model)?.moduleOrder == ["b", "a"])
    }

    @Test func changesNameAndPatternWithOneUndo() async throws {
        let kept = FolderNameSettings(
            enabledModules: ["a", "b"], moduleOrder: [], patterns: ["a": "{text}", "b": "{seq}"])
        let model = await model(kept)
        let undo = UndoManager()
        undo.groupsByEvent = false
        undo.beginUndoGrouping()
        await model.changeFolder(
            ["Tax"], of: "t",
            to: .init(name: "Taxes", pattern: .set("{date}"), newAddOn: "new"), undoManager: undo)
        undo.endUndoGrouping()
        let changed = model.templates[0].root.folder(at: ["Taxes"])
        #expect(changed?.names?.patterns == ["a": "{date}", "b": "{seq}"], "the other's stays")
        undo.undo()
        #expect(await eventually { names(model) == kept })
        #expect(!undo.canUndo)
    }

    @Test func aPatternThatCannotBeReadChangesNothing() async {
        let model = await model(nil)
        let problem = await model.changeFolder(
            ["Tax"], of: "t",
            to: .init(name: "Taxes", pattern: .set("{date"), newAddOn: "new"), undoManager: nil)
        #expect(problem != nil)
        #expect(model.templates[0].root.folder(at: ["Tax"]) != nil)
    }

    @Test func aRenamedFolderCanLoseItsPattern() async {
        let model = await model(
            FolderNameSettings(enabledModules: ["a"], moduleOrder: [], patterns: ["a": "{seq}"]))
        await model.changeFolder(
            ["Tax"], of: "t",
            to: .init(name: "Taxes", pattern: .remove, newAddOn: "new"), undoManager: nil)
        let changed = model.templates[0].root.folder(at: ["Taxes"])
        #expect(changed != nil)
        #expect(changed?.names == nil)
    }

    @Test func aFolderWithoutNamesGetsTheAddOnOfANewFolder() async {
        let model = await model(nil)
        await model.setPattern("{date}", at: ["Tax"], of: "t", newAddOn: "new", undoManager: nil)
        #expect(names(model)?.enabledModules == ["new"])
        #expect(names(model)?.pattern == "{date}")
    }

    @Test func deletingATemplateIsToldBeforeAndRestoringItAfter() async throws {
        let model = await model(nil)
        var told: [String] = []
        model.willDelete = { [weak model] in
            told.append("delete \($0.name), \(model?.templates.count ?? 0) there")
        }
        model.didRestore = { [weak model] in
            told.append("restore \($0.name), \(model?.templates.count ?? 0) there")
        }
        let undoManager = UndoManager()
        await model.delete("t", undoManager: undoManager)
        undoManager.undo()
        for _ in 0..<1_000 where told.count < 2 { await Task.yield() }
        #expect(told == ["delete T, 1 there", "restore T, 1 there"])
    }

    @Test func aPatternWithAProblemIsNotTaken() async {
        let model = await model(nil)
        let problem = await model.setPattern(
            "{date", at: ["Tax"], of: "t", newAddOn: "new", undoManager: nil)
        #expect(problem != nil)
        #expect(names(model) == nil)
    }
}
