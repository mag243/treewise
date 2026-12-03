import Foundation
import Synchronization
import Testing
import TreewiseCore
import TreewiseModuleInterface
import TreewiseTestSupport
import TreewiseUI

/// A file's contents read once: what an add-on found is kept and given again (ADR 0059).
@MainActor
@Suite struct NameReviewContentCacheTests {
    private static let contents = AddOnDescription(
        id: "contents", contentTypes: ["public.item"], neededContent: [.text],
        fields: [.init(name: "sender", kind: .text)], defaultTemplate: "Co {sender}",
        isFree: false, name: "Contents", contentReadTypes: ["com.adobe.pdf"],
        builtInWords: [
            "nl": Self.words("Factuurnummer"), "en": Self.words("Invoice number"),
            "de": Self.words("Rechnungsnummer"),
        ])

    private static func words(_ label: String) -> RecognitionList {
        var list = RecognitionList()
        list.add(label, to: .number)
        return list
    }
    private static let item: FileItem.ID = "Docs/scan.pdf"

    private let fileSystem = ChangingFileSystem()
    private let cache = MemoryContentValues()

    init() async throws {
        let volume = try await fileSystem.item(at: "documents").volume
        fileSystem.add(
            FileItem(id: "Docs", name: "Docs", kind: .folder, parentID: "documents", volume: volume)
        )
        fileSystem.add(
            FileItem(id: Self.item, name: "scan.pdf", kind: .file, parentID: "Docs", volume: volume)
        )
    }

    private func host(finding values: [String: NameTemplate.Value]) -> ScriptedModuleHost {
        let host = ScriptedModuleHost(
            modules: [Self.contents], answers: ["contents": .success([[:]])])
        host.setContentValues(values, for: "contents")
        return host
    }

    /// The kinds of content each request asked the extraction for, in order.
    private let askedKinds = AskedKinds()

    private func review(
        _ host: ScriptedModuleHost, contents: ModuleContent = ModuleContent(text: "Invoice"),
        type: String = "com.adobe.pdf", recognition: RecognitionList = RecognitionList(),
        readsContents: Bool = true, preferred: [String] = ["nl-NL"]
    ) async throws {
        let askedKinds = askedKinds
        let folder = try await fileSystem.item(at: "Docs")
        let store = MemoryFolderSettings()
        await store.save(
            FolderSettings(enabledModules: ["contents"], templates: [:]), forFolderAt: "Docs")
        let model = NameReviewModel(
            folder: folder, scope: .wholeFolder, selection: [],
            dependencies: .init(
                operations: fileSystem, host: host, store: store,
                defaultPattern: "Co {sender}", addOns: AddOnPreferences(),
                makeRequest: { item, _ in
                    NameRequest(
                        id: item.id.rawValue, name: item.name, contentType: type,
                        byteCount: nil, created: nil, modified: nil, siblingNames: [])
                },
                makeContentRequest: { item, kinds, _ in
                    askedKinds.kinds.withLock { $0.append(kinds) }
                    return ContentRequest(
                        id: item.id.rawValue, contentType: type, byteCount: nil,
                        created: nil, modified: nil, content: contents)
                },
                contentValues: cache, recognition: { recognition },
                readsContents: { readsContents }, preferredLanguages: { preferred }))
        await model.start()
        await model.waitUntilRead()
    }

    @Test func readsAFilesContentsOnceAcrossReviews() async throws {
        let found: [String: NameTemplate.Value] = ["sender": .text("Kleine Bakker")]
        let first = host(finding: found)
        try await review(first)
        let second = host(finding: found)
        try await review(second)
        #expect(first.contentRequests.count == 1)
        #expect(second.contentRequests.isEmpty)
        #expect(second.requests.first?.contentValues == found)
    }

    /// A file the add-on finds nothing in is not read again at the next review.
    @Test func keepsAnEmptyAnswer() async throws {
        try await review(host(finding: [:]))
        let second = host(finding: [:])
        try await review(second)
        #expect(second.contentRequests.isEmpty)
    }

    /// An add-on that may not work, as before its trial, gets no contents, and what it would
    /// find then is not kept to stick once it may (ADR 0071).
    @Test func readsNoContentsForAnAddOnThatMayNotWork() async throws {
        let host = host(finding: ["sender": .text("Kleine Bakker")])
        host.setLicenceState(.notTried, for: "contents")
        try await review(host)
        #expect(host.contentRequests.isEmpty)
        #expect(await cache.isEmpty)
    }

    /// Until this Mac said that the add-on reads documents' text, as when a name is
    /// renamed before Suggest Names was opened, it gets no contents (ADR 0161).
    @Test func readsNoContentsBeforeTheNoticeWasShown() async throws {
        let host = host(finding: ["sender": .text("Kleine Bakker")])
        try await review(host, readsContents: false)
        #expect(host.contentRequests.isEmpty)
        #expect(await cache.isEmpty)
    }

    @Test func asksNothingOfAFileWithoutContents() async throws {
        let host = host(finding: ["sender": .text("Kleine Bakker")])
        try await review(host, contents: ModuleContent())
        #expect(host.contentRequests.isEmpty)
    }

    /// The user's words change what an add-on finds, so a file is read again with them,
    /// and the add-on gets them (ADR 0059, ADR 0159).
    @Test func readsAFileAgainWithTheUsersNewWords() async throws {
        try await review(host(finding: [:]))
        var words = RecognitionList()
        words.add("Fact.nr.", to: .number)
        let second = host(finding: [:])
        try await review(second, recognition: words)
        #expect(second.contentRequests.count == 1)
        #expect(second.contentRequests.first?.request.recognition == words)
    }

    /// An add-on that reads only PDFs is asked nothing of a text file, which is not read
    /// for it (ADR 0059).
    @Test func readsNoContentsOfATypeTheAddOnDoesNotRead() async throws {
        let host = host(finding: ["sender": .text("Kleine Bakker")])
        try await review(host, type: "public.plain-text")
        #expect(host.contentRequests.isEmpty)
        #expect(await cache.isEmpty)
    }

    /// The add-on reads with the languages of the Mac it has words in, and English
    /// (ADR 0162).
    @Test func readsWithTheLanguagesInUse() async throws {
        let host = host(finding: [:])
        try await review(host, preferred: ["nl-NL"])
        #expect(host.contentRequests.first?.request.languages == ["nl", "en"])
    }

    @Test func readsWithoutALanguageTheUserTurnedOff() async throws {
        var words = RecognitionList()
        words.setLanguage("en", on: false)
        let host = host(finding: [:])
        try await review(host, recognition: words, preferred: ["nl-NL"])
        #expect(host.contentRequests.first?.request.languages == ["nl"])
    }

    /// A language added on the Mac changes what the add-on finds, so a file is read again.
    @Test func readsAFileAgainInALanguageAdded() async throws {
        try await review(host(finding: [:]), preferred: ["nl-NL"])
        let second = host(finding: [:])
        try await review(second, preferred: ["nl-NL", "de-DE"])
        #expect(second.contentRequests.count == 1)
    }

    // MARK: - A sender's logo (ADR 0163)

    private static let logoReader = AddOnDescription(
        id: "contents", contentTypes: ["public.item"], neededContent: [.text, .pictureText],
        fields: [.init(name: "sender", kind: .text)], defaultTemplate: "Co {sender}",
        isFree: false, name: "Contents", contentReadTypes: ["com.adobe.pdf"])

    private func logoHost(finding values: [String: NameTemplate.Value]) -> ScriptedModuleHost {
        let host = ScriptedModuleHost(
            modules: [Self.logoReader], answers: ["contents": .success([[:]])])
        host.setContentValues(values, for: "contents")
        return host
    }

    @Test func readsTheLogoWhenTheTextGivesNoSender() async throws {
        let host = logoHost(finding: [:])
        try await review(host)
        #expect(host.contentRequests.count == 2)
        let kinds = askedKinds.kinds.withLock { $0 }
        #expect(kinds.first?.contains(.pictureText) == false)
        #expect(kinds.last?.contains(.pictureText) == true)
    }

    @Test func readsNoLogoWhenTheTextGivesASender() async throws {
        let host = logoHost(finding: ["sender": .text("Kleine Bakker")])
        try await review(host)
        #expect(host.contentRequests.count == 1)
        #expect(askedKinds.kinds.withLock { $0 }.allSatisfy { !$0.contains(.pictureText) })
    }
}

/// The kinds of content each request asked the extraction for, in order, kept across the
/// reading's tasks.
final class AskedKinds: Sendable {
    let kinds = Mutex<[Set<ModuleContentKind>]>([])
}
