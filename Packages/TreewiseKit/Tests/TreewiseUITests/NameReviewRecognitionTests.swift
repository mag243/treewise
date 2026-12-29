import Foundation
import Testing
import TreewiseCore
import TreewiseModuleInterface
import TreewiseTestSupport

@testable import TreewiseUI

/// The folder's pattern recognized again with what its documents say (ADR 0168): the names
/// alone give `{text}`; with each document's sender the add-on gives `{sender} {text}`.
@MainActor
@Suite struct NameReviewRecognitionTests {
    private static let contents = AddOnDescription(
        id: "contents", contentTypes: ["public.item"], neededContent: [.text],
        fields: [.init(name: "sender", kind: .text), .init(name: "text", kind: .text)],
        defaultTemplate: "{text}", isFree: false, name: "Contents",
        contentReadTypes: ["com.adobe.pdf"])
    /// The same add-on reading the logos of documents whose text gives no sender too.
    private static let contentsAndLogos = AddOnDescription(
        id: "contents", contentTypes: ["public.item"], neededContent: [.text, .pictureText],
        fields: [.init(name: "sender", kind: .text), .init(name: "text", kind: .text)],
        defaultTemplate: "{text}", isFree: false, name: "Contents",
        contentReadTypes: ["com.adobe.pdf"])
    /// An add-on that reads names only, on where the one that reads contents is off.
    private static let names = AddOnDescription(
        id: "names", contentTypes: ["public.item"], neededContent: [],
        fields: [.init(name: "text", kind: .text)], defaultTemplate: "{text}", isFree: true,
        name: "Names")
    private static let fromNames = "{text}"
    private static let fromContents = "{sender} {text}"
    private static let files = ["Acme Invoice.pdf", "Bakker Cake.pdf", "Cobalt Quote.pdf"]

    private let fileSystem = ChangingFileSystem()

    init() async throws {
        let volume = try await fileSystem.item(at: "documents").volume
        fileSystem.add(
            FileItem(id: "Docs", name: "Docs", kind: .folder, parentID: "documents", volume: volume)
        )
        for name in Self.files {
            fileSystem.add(
                FileItem(
                    id: FileItem.ID("Docs/\(name)"), name: name, kind: .file, parentID: "Docs",
                    volume: volume))
        }
    }

    /// A host whose add-on recognizes `{text}` from the names and `{sender} {text}` once it
    /// is given what the documents say.
    private func host() -> ScriptedModuleHost {
        let host = ScriptedModuleHost(
            modules: [Self.contents, Self.names],
            answers: ["contents": .success([[:]]), "names": .success([[:]])])
        host.setContentValues(["sender": .text("Acme")], for: "contents")
        host.setDerivedTemplates([Self.fromNames], for: "contents")
        host.setDerivedTemplatesWithContents([Self.fromContents, Self.fromNames], for: "contents")
        return host
    }

    /// A host whose add-on finds each document's sender only in its logo.
    private func logoHost() -> ScriptedModuleHost {
        let host = ScriptedModuleHost(
            modules: [Self.contentsAndLogos, Self.names],
            answers: ["contents": .success([[:]]), "names": .success([[:]])])
        host.setContentValues(["kind": .text("invoice")], for: "contents")
        host.setLogoContentValues(["sender": .text("Acme")], for: "contents")
        host.setDerivedTemplates([Self.fromNames], for: "contents")
        host.setDerivedTemplatesWithContents([Self.fromContents, Self.fromNames], for: "contents")
        return host
    }

    private func review(
        _ host: ScriptedModuleHost, templates: [String: String] = [:], readsContents: Bool = true,
        enabled: [String] = ["contents"], typedWhileReading: String? = nil
    ) async throws -> NameReviewModel {
        let folder = try await fileSystem.item(at: "Docs")
        let store = MemoryFolderSettings()
        await store.save(
            FolderSettings(enabledModules: enabled, templates: templates),
            forFolderAt: "Docs")
        let model = NameReviewModel(
            folder: folder, scope: .wholeFolder, selection: [],
            dependencies: .init(
                operations: fileSystem, host: host, store: store,
                defaultPattern: "{text}", addOns: AddOnPreferences(),
                makeRequest: { item, _ in
                    NameRequest(
                        id: item.id.rawValue, name: item.name, contentType: "com.adobe.pdf",
                        byteCount: nil, created: nil, modified: nil, siblingNames: [])
                },
                makeContentRequest: { item, kinds, _ in
                    ContentRequest(
                        id: item.id.rawValue, contentType: "com.adobe.pdf", byteCount: nil,
                        created: nil, modified: nil,
                        content: ModuleContent(
                            text: "Invoice",
                            pictureText: kinds.contains(.pictureText) ? ["ACME"] : nil))
                },
                readsContents: { readsContents }))
        await model.start()
        if let typedWhileReading { await model.setTemplate("contents", to: typedWhileReading) }
        await model.waitUntilRead()
        return model
    }

    private func pattern(in model: NameReviewModel) -> String? {
        model.modules.first { $0.id == "contents" }?.templateText
    }

    /// A sender only a logo gives counts too: the logos of the files read for recognizing
    /// whose text gives none are read (ADR 0168, amended 2026-12-05).
    @Test func readsTheLogosOfDocumentsWhoseTextGivesNoSender() async throws {
        let host = logoHost()
        let model = try await review(host)
        #expect(pattern(in: model) == Self.fromContents)
        let found = host.foundAskedAbout.last?.found ?? [:]
        #expect(Set(found.keys) == Set(Self.files))
        #expect(found.values.allSatisfy { $0["sender"] == .text("Acme") })
    }

    /// Recognizing gets every candidate the documents gave, by name (ADR 0169).
    @Test func recognizesWithTheCandidatesTheDocumentsGave() async throws {
        let host = host()
        let candidates = ["sender": [ScoredValue(.text("Acme"), score: 0.7)]]
        host.setContentCandidates(candidates, for: "contents")
        _ = try await review(host)
        let asked = host.candidatesAskedAbout.last { $0.moduleID == "contents" }?.candidates
        #expect(asked == Dictionary(uniqueKeysWithValues: Self.files.map { ($0, candidates) }))
    }

    /// The recognized pattern stays in force while the one typed cannot be used, so that is
    /// what is kept, and nothing that cannot be used is saved.
    @Test func aPatternThatCannotBeUsedIsNotKept() async throws {
        let model = try await review(host())
        await model.setTemplate("contents", to: "{sender} {tex")
        await model.setTemplate("contents", to: "{date")
        #expect(model.modules.first { $0.id == "contents" }?.templateProblem != nil)
        #expect(pattern(in: model) == "{date", "what is typed still shows")
        #expect(model.settingsToKeep.templates["contents"] == Self.fromContents)
        #expect(!model.offersKeepingSettings)
        #expect(!model.canSavePattern(of: "contents"))

        await model.setTemplate("contents", to: "{text} x")
        #expect(model.settingsToKeep.templates["contents"] == "{text} x")
        #expect(model.offersKeepingSettings)
        #expect(model.canSavePattern(of: "contents"))
    }

    @Test func takesThePatternTheDocumentsShow() async throws {
        let model = try await review(host())
        #expect(pattern(in: model) == Self.fromContents)
    }

    /// What is typed first may not be usable yet; it stays in the field.
    @Test func keepsAnUnfinishedPatternWhileTheDocumentsAreRead() async throws {
        let model = try await review(host(), typedWhileReading: "{da")
        #expect(pattern(in: model) == "{da")
        // The one in force is the add-on's default, which is not kept as the folder's own.
        #expect(model.settingsToKeep.templates["contents"] == nil)
    }

    /// Every name fits `{text}`, so no row reads its document; recognizing reads them.
    @Test func readsTheDocumentsOfNamesThatAlreadyFit() async throws {
        let host = host()
        _ = try await review(host)
        let found = host.foundAskedAbout.last { !$0.found.isEmpty }?.found
        #expect(found?.keys.sorted() == Self.files)
        #expect(found?["Bakker Cake.pdf"]?["sender"] == .text("Acme"))
    }

    @Test func keepsTheUsersOwnPattern() async throws {
        let host = host()
        let model = try await review(host, templates: ["contents": "{text} x"])
        #expect(pattern(in: model) == "{text} x")
        #expect(host.foundAskedAbout.allSatisfy { $0.found.isEmpty })
    }

    /// Before this Mac said that add-ons read documents (ADR 0161), nothing is read.
    @Test func keepsThePatternFromTheNamesWhenDocumentsAreNotRead() async throws {
        let host = host()
        let model = try await review(host, readsContents: false)
        #expect(pattern(in: model) == Self.fromNames)
        #expect(host.contentRequests.isEmpty)
    }

    /// Recognizing again once per review: rows read later do not ask once more.
    @Test func asksWithWhatTheDocumentsSayOnce() async throws {
        let host = host()
        _ = try await review(host)
        #expect(host.foundAskedAbout.filter { !$0.found.isEmpty }.count == 1)
    }

    @Test func readsNoDocumentsForAnAddOnThatIsOff() async throws {
        let host = host()
        _ = try await review(host, enabled: ["names"])
        #expect(host.contentRequests.isEmpty)
    }

    /// An add-on turned on in the overview recognizes with the documents too.
    @Test func recognizesForAnAddOnTurnedOnInTheOverview() async throws {
        let model = try await review(host(), enabled: ["names"])
        await model.setModule("contents", on: true)
        await model.waitUntilRead()
        #expect(pattern(in: model) == Self.fromContents)
    }

    /// Recognize Again recognizes with what was read, after the user's own pattern.
    @Test func recognizesAgainWithWhatWasRead() async throws {
        let host = host()
        let model = try await review(host)
        await model.setTemplate("contents", to: "{text} x")
        await model.resetTemplate("contents")
        #expect(pattern(in: model) == Self.fromContents)
    }

    @Test func spreadsTheFilesReadOverTheFolder() {
        #expect(NameReviewModel.spread(Array(0..<10), atMost: 4) == [0, 2, 5, 7])
        #expect(NameReviewModel.spread(Array(0..<3), atMost: 4) == [0, 1, 2])
    }
}
