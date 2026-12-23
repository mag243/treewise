import Foundation
import Testing
import TreewiseCore
import TreewiseFileNamePatternsModule
import TreewiseFileSystem
import TreewiseModuleInterface
import TreewiseTestSupport

@testable import TreewiseUI

/// Suggest Names says when a folder's pattern changed, and goes back to the pattern of the
/// folder's template (ADR 0198).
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

    private func review(templates: [FolderTemplate]) async throws -> NameReviewModel {
        let runner = FileOperationRunner(
            locations: .init(
                home: root.url, applications: root.url("Applications"), mountedVolumes: { [] }))
        let papers = FileItem.ID(root.url("2026/Papers").path)
        let browser = await makeBrowser(fileSystem: runner, at: papers)
        browser.folderTemplates = MemoryFolderTemplates(templates)
        let folder = try await LocalFileSystem().item(at: papers)
        let review = try #require(
            await browser.makeNameReview(of: [], in: folder, host: host, store: store))
        await review.start()
        await review.waitUntilRead()
        return review
    }

    @Test func keepingAnotherPatternSaysSo() async throws {
        let review = try await review(templates: [])
        #expect(review.changedNames == nil)
        await review.setTemplate(Self.patterns, to: "{text}")
        await review.keepSettings()
        #expect(review.changedNames?.pattern == "{text}")
    }

    @Test func keepingTheSamePatternSaysNothing() async throws {
        let first = try await review(templates: [])
        await first.setTemplate(Self.patterns, to: "{text}")
        await first.keepSettings()
        let second = try await review(templates: [])
        await second.keepSettings()
        #expect(second.changedNames == nil)
    }

    @Test func goesBackToTheTemplatesPattern() async throws {
        let review = try await review(templates: [Self.template("Household")])
        #expect(
            review.templatePattern(for: Self.patterns)
                == TemplatePattern(templateName: "Household", text: Self.inTemplate))
        await review.useTemplatePattern(for: Self.patterns)
        #expect(review.modules.first?.templateText == Self.inTemplate)
        #expect(review.templatePattern(for: Self.patterns) == nil, "it has it already")
        #expect(review.offersKeepingSettings, "kept as any other change")
    }

    @Test func noTemplateIsOfferedAmongSeveralGuessed() async throws {
        let review = try await review(
            templates: [Self.template("Household"), Self.template("Club")])
        #expect(review.templatePattern(for: Self.patterns) == nil)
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

    @Test func aFolderWithoutNamesGetsTheAddOnOfANewFolder() async {
        let model = await model(nil)
        await model.setPattern("{date}", at: ["Tax"], of: "t", newAddOn: "new", undoManager: nil)
        #expect(names(model)?.enabledModules == ["new"])
        #expect(names(model)?.pattern == "{date}")
    }

    @Test func aPatternWithAProblemIsNotTaken() async {
        let model = await model(nil)
        let problem = await model.setPattern(
            "{date", at: ["Tax"], of: "t", newAddOn: "new", undoManager: nil)
        #expect(problem != nil)
        #expect(names(model) == nil)
    }
}
