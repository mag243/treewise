import Foundation
import Testing
import TreewiseCore
import TreewiseModuleInterface
import TreewiseTestSupport

@testable import TreewiseUI

/// A new name writes its sender with the right spelling, as the folder's repairs do (ADR
/// 0171). Every name here is made up.
@MainActor
@Suite struct NameReviewNewNameSpellingTests {
    private static let contents = AddOnDescription(
        id: "contents", contentTypes: ["public.item"], neededContent: [.text],
        fields: [.init(name: "sender", kind: .text), .init(name: "text", kind: .text)],
        defaultTemplate: "{text}", isFree: false, name: "Contents",
        contentReadTypes: ["com.adobe.pdf"])
    private static let files = [
        "Acme Kabel - Cake.pdf", "Acme Kabel - Quote.pdf", "Acme Kabel - Bill.pdf", "scan.pdf",
    ]

    private let fileSystem = ChangingFileSystem()
    private let store = MemoryFolderSettings()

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
        await store.save(
            FolderSettings(enabledModules: ["contents"], templates: [:]), forFolderAt: "Docs")
    }

    /// The add-on gives the scan's sender in capitals, as its logo writes it; the folder's
    /// documents spell it `Acme Kabel`.
    @Test func aNewNameWritesTheSenderWithItsRightSpelling() async throws {
        let host = ScriptedModuleHost(
            modules: [Self.contents],
            answers: [
                "contents": .success([["sender": .text("ACME KABEL"), "text": .text("Invoice")]])
            ])
        host.setContentValues(["sender": .text("Acme Kabel")], for: "contents")
        host.setDerivedTemplates(["{text}"], for: "contents")
        host.setDerivedTemplatesWithContents(["{sender} - {text}", "{text}"], for: "contents")
        let model = NameReviewModel(
            folder: try await fileSystem.item(at: "Docs"), scope: .wholeFolder, selection: [],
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
        await model.waitUntilRead()
        let scan = try #require(model.rows.first { $0.originalName == "scan.pdf" })
        #expect(scan.currentName == "Acme Kabel - Invoice.pdf")
    }
}
