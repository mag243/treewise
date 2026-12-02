import Foundation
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
        isFree: true, name: "Contents")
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

    private func review(_ host: ScriptedModuleHost) async throws {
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
                        id: item.id.rawValue, name: item.name, contentType: "com.adobe.pdf",
                        byteCount: nil, created: nil, modified: nil, siblingNames: [])
                },
                makeContentRequest: { item, _, _ in
                    ContentRequest(
                        id: item.id.rawValue, contentType: "com.adobe.pdf", byteCount: nil,
                        created: nil, modified: nil, content: ModuleContent(text: "Invoice"))
                },
                contentValues: cache))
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

    /// An add-on without a licence finds nothing, which must not stick once it has one.
    @Test func keepsNoEmptyAnswer() async throws {
        try await review(host(finding: [:]))
        #expect(await cache.isEmpty)
    }
}
