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
    /// An add-on that reads each document's sender.
    private static let contents = AddOnDescription(
        id: "names", contentTypes: ["public.item"], neededContent: [.text],
        fields: [.init(name: "sender", kind: .text), .init(name: "text", kind: .text)],
        defaultTemplate: "{text}", isFree: false, name: "Contents",
        contentReadTypes: ["com.adobe.pdf"])
    private static let withSender = "{sender} - {text}"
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

    /// A host whose add-on reads `Doc` as each document's sender, and with it finds
    /// `withSender` in the examples' names.
    private func hostThatReadsContents() -> ScriptedModuleHost {
        let host = ScriptedModuleHost(
            modules: [Self.contents], answers: ["names": .success([["text": .text("Letter")]])])
        host.setContentValues(["sender": .text("Doc")], for: "names")
        host.setDerivedTemplates(
            [Self.fromExamples], for: "names", askedAbout: Self.examples,
            withContents: [Self.withSender, Self.fromExamples])
        return host
    }

    private func review(
        _ host: ScriptedModuleHost, own: String? = nil, byExample: Bool = true,
        waitingUntilRead: Bool = true
    ) async throws -> NameReviewModel {
        let folder = try await fileSystem.item(at: "Docs")
        await store.save(
            FolderSettings(enabledModules: ["names"], templates: own.map { ["names": $0] } ?? [:]),
            forFolderAt: "Docs")
        var examples: [FileItem] = []
        for name in byExample ? Self.examples : [] {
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
                },
                makeContentRequest: { item, _, _ in
                    ContentRequest(
                        id: item.id.rawValue, contentType: "com.adobe.pdf", byteCount: nil,
                        created: nil, modified: nil, content: ModuleContent(text: "Invoice"))
                },
                readsContents: { true }))
        await model.start()
        if waitingUntilRead { await model.waitUntilRead() }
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

    /// The documents of the examples say more than their names (ADR 0168): the add-on is
    /// asked again with what they gave, for the examples alone.
    @Test func recognizesAgainWithWhatTheExamplesDocumentsSay() async throws {
        let host = hostThatReadsContents()
        let model = try await review(host)
        let module = try #require(model.modules.first)
        #expect(module.templateText == Self.withSender)
        #expect(module.origin == .examples)
        let asked = zip(host.namesAskedAbout, host.foundAskedAbout)
            .filter { Set($0.0) == Set(Self.examples) }.map(\.1.found)
        #expect(asked.last?.isEmpty == false)
        #expect(asked.allSatisfy { Set($0.keys).isSubset(of: Self.examples) })
    }

    /// Recognize Again returns to the examples' pattern, and leaves the folder's own.
    @Test func recognizingAgainKeepsTheFoldersOwnPattern() async throws {
        let model = try await review(host(), own: "Scan {text}")
        await model.resetTemplate("names")
        #expect(model.modules.first?.templateText == Self.fromExamples)
        #expect(model.modules.first?.origin == .examples)
        #expect(await store.settings(forFolderAt: "Docs")?.templates["names"] == "Scan {text}")
    }

    /// The examples' pattern can be kept for a later time, without renaming (ADR 0176).
    @Test func keepsTheExamplesPatternWhenAsked() async throws {
        let model = try await review(host())
        #expect(model.offersKeepingSettings)
        await model.keepSettings()
        #expect(await store.settings(forFolderAt: "Docs")?.templates["names"] == Self.fromExamples)
        #expect(!model.offersKeepingSettings)
    }

    /// The documents may still add to the examples' pattern, so it is not offered to keep
    /// while they are read (ADR 0176).
    @Test func offersNoKeepingOfTheExamplesPatternWhileDocumentsAreRead() async throws {
        let model = try await review(hostThatReadsContents(), waitingUntilRead: false)
        #expect(model.readingCount > 0)
        #expect(!model.offersKeepingSettings)
        await model.waitUntilRead()
        #expect(model.modules.first?.templateText == Self.withSender)
        #expect(model.offersKeepingSettings)
    }

    /// So may the folder's documents to the pattern recognized in the folder (ADR 0195).
    @Test func offersNoKeepingOfTheFoldersPatternWhileDocumentsAreRead() async throws {
        let host = hostThatReadsContents()
        host.setDerivedTemplate("Scan {text}", for: "names")
        let model = try await review(host, byExample: false, waitingUntilRead: false)
        #expect(model.readingCount > 0)
        #expect(model.modules.first?.origin == .derived)
        #expect(!model.offersKeepingSettings)
        await model.waitUntilRead()
        #expect(model.modules.first?.origin == .derived)
        #expect(model.offersKeepingSettings)
    }

    /// The examples' documents are read before the other files', so the pattern they give
    /// does not wait for a large folder (ADR 0175).
    @Test func readsTheExamplesDocumentsFirst() async throws {
        let volume = try await fileSystem.item(at: "documents").volume
        for number in 1...40 {
            let name = "A scan \(number).pdf"
            fileSystem.add(
                FileItem(
                    id: FileItem.ID("Docs/\(name)"), name: name, kind: .file, parentID: "Docs",
                    volume: volume))
        }
        let host = hostThatReadsContents()
        _ = try await review(host)
        var read: [String] = []
        for id in host.contentRequests.map(\.request.id) where !read.contains(id) {
            read.append(id)
        }
        let last = Self.examples.compactMap { read.firstIndex(of: "Docs/\($0)") }.max()
        // The rows being read at that moment may go before them, and no more.
        #expect(try #require(last) < Self.examples.count + NameReviewModel.contentReadersAtOnce)
    }
}
