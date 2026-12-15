import Foundation
import Testing
import TreewiseCore
import TreewiseModuleInterface
import TreewiseTestSupport

@testable import TreewiseUI

/// Names suggested by example of the selection (ADR 0175): the pattern is recognized in
/// the selected files and the whole folder is judged against it.
@MainActor
@Suite struct NameReviewExamplesTests {
    private static let names = AddOnDescription(
        id: "names", contentTypes: ["public.item"], neededContent: [],
        fields: [.init(name: "text", kind: .text)], defaultTemplate: "{text}", isFree: true,
        name: "Names")
    private static let examples = ["Doc - Roof.pdf", "Doc - Hedge.pdf", "Doc - Meter.pdf"]
    private static let others = ["scan 1.pdf", "scan 2.pdf", "letter.pdf", "IMG_4411.pdf"]
    private static let fromExamples = "Doc - {text}"

    private let fileSystem = ChangingFileSystem()
    private let store = MemoryFolderSettings()

    init() async throws {
        let volume = try await fileSystem.item(at: "documents").volume
        fileSystem.add(
            FileItem(id: "Docs", name: "Docs", kind: .folder, parentID: "documents", volume: volume)
        )
        for name in Self.examples + Self.others {
            fileSystem.add(
                FileItem(
                    id: FileItem.ID("Docs/\(name)"), name: name, kind: .file, parentID: "Docs",
                    volume: volume))
        }
    }

    /// A host whose add-on finds no pattern in the folder and `fromExamples`, with a plainer
    /// one, in `found`'s names.
    private func host(inExamples found: [String] = [fromExamples, "{text}"]) -> ScriptedModuleHost {
        let host = ScriptedModuleHost(
            modules: [Self.names], answers: ["names": .success([["text": .text("Letter")]])])
        host.setDerivedTemplates(found, for: "names", askedAbout: Self.examples)
        return host
    }

    private func review(_ host: ScriptedModuleHost, own: String? = nil) async throws
        -> NameReviewModel
    {
        let folder = try await fileSystem.item(at: "Docs")
        await store.save(
            FolderSettings(enabledModules: ["names"], templates: own.map { ["names": $0] } ?? [:]),
            forFolderAt: "Docs")
        var examples: [FileItem] = []
        for name in Self.examples {
            examples.append(try await fileSystem.item(at: FileItem.ID("Docs/\(name)")))
        }
        let model = NameReviewModel(
            folder: folder, scope: .wholeFolder, selection: [], examples: examples,
            dependencies: .init(
                operations: fileSystem, host: host, store: store, defaultPattern: "{text}",
                addOns: AddOnPreferences(),
                makeRequest: { item, _ in
                    NameRequest(
                        id: item.id.rawValue, name: item.name, contentType: "com.adobe.pdf",
                        byteCount: nil, created: nil, modified: nil, siblingNames: [])
                }))
        await model.start()
        await model.waitUntilRead()
        return model
    }

    @Test func takesThePatternOfTheExamples() async throws {
        let host = host()
        let model = try await review(host)
        let module = try #require(model.modules.first)
        #expect(module.templateText == Self.fromExamples)
        #expect(module.origin == .examples)
        #expect(host.namesAskedAbout.contains(Self.examples))
    }

    /// Every file of the folder is judged: the examples fit, the others get a row.
    @Test func judgesTheWholeFolderAgainstIt() async throws {
        let model = try await review(host())
        #expect(Set(model.rows.map(\.originalName)) == Set(Self.others))
        #expect(Set(model.hiddenRows.map(\.originalName)) == Set(Self.examples))
    }

    @Test func listsTheExamplesPatternsWithHowManyExamplesFit() async throws {
        let model = try await review(host())
        #expect(
            model.modules.first?.exampleCandidates == [
                PatternCandidate(text: Self.fromExamples, fits: 3, of: 3),
                PatternCandidate(text: "{text}", fits: 3, of: 3),
            ])
    }

    /// Asking by example is asking for this pattern, also where the folder has one typed.
    @Test func goesBeforeThePatternTypedForTheFolder() async throws {
        let model = try await review(host(), own: "Scan {text}")
        #expect(model.modules.first?.templateText == Self.fromExamples)
    }

    @Test func leavesTheFoldersPatternUntilNamesAreRenamed() async throws {
        let model = try await review(host(), own: "Scan {text}")
        _ = model
        #expect(await store.settings(forFolderAt: "Docs")?.templates["names"] == "Scan {text}")
    }

    @Test func keepsThePatternForTheFolderOnceNamesAreRenamed() async throws {
        // One file to name, as the scripted add-on gives every file the same text.
        for name in Self.others where name != "letter.pdf" {
            fileSystem.remove(FileItem.ID("Docs/\(name)"))
        }
        let model = try await review(host())
        let row = try #require(model.rows.first { $0.originalName == "letter.pdf" })
        #expect(model.approve(row.id) == nil)
        await model.apply()
        #expect(model.outcome?.renamed.isEmpty == false)
        #expect(await store.settings(forFolderAt: "Docs")?.templates["names"] == Self.fromExamples)
    }

    @Test func saysThatTheExamplesGaveNoPattern() async throws {
        let model = try await review(host(inExamples: []))
        let module = try #require(model.modules.first)
        #expect(module.origin != .examples)
        #expect(module.examplesGaveNoPattern)
    }
}
