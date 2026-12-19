import Foundation
import Testing
import TreewiseCore
import TreewiseModuleInterface
import TreewiseTestSupport

@testable import TreewiseUI

/// A name that names its kind of document otherwise than the folder's pattern writes it gets
/// a repair row, and the user can keep their own word in the pattern (ADR 0171). Every name
/// here is made up.
@MainActor
@Suite struct NameReviewKindRepairTests {
    private static let names = AddOnDescription(
        id: "names", contentTypes: ["public.item"], neededContent: [],
        fields: [.init(name: "text", kind: .text)], defaultTemplate: "{text}", isFree: true,
        name: "Names")
    private static let other = "Acme - Nota.pdf"
    private static let files = [other, "Bakker - Factuur.pdf", "Cobalt - Offerte.pdf"]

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
            FolderSettings(enabledModules: ["names"], templates: ["names": "{text} - {kind}"]),
            forFolderAt: "Docs")
    }

    private func review() async throws -> NameReviewModel {
        let host = ScriptedModuleHost(modules: [Self.names], answers: ["names": .success([[:]])])
        let model = NameReviewModel(
            folder: try await fileSystem.item(at: "Docs"), scope: .wholeFolder, selection: [],
            dependencies: .init(
                operations: fileSystem, host: host, store: store, defaultPattern: "{text}",
                addOns: AddOnPreferences(),
                makeRequest: { item, _ in
                    NameRequest(
                        id: item.id.rawValue, name: item.name, contentType: "com.adobe.pdf",
                        byteCount: nil, created: nil, modified: nil, siblingNames: [])
                }))
        await model.start()
        return model
    }

    /// The folder's names are Dutch, so `Factuur` is right, whatever the Mac's language.
    @Test func anotherWordForTheKindGetsARepairInTheFoldersLanguage() async throws {
        let model = try await review()
        #expect(model.rows.map(\.originalName) == [Self.other])
        #expect(model.rows.first?.currentName == "Acme - Factuur.pdf")
        #expect(model.rows.first?.currentRepair == .kind)
    }

    @Test func approveAllTakesTheKindRepair() async throws {
        let model = try await review()
        model.approveAll()
        #expect(model.rows.first?.state == .approved)
    }

    @Test func theWordTheRepairReplacesCanBeKept() async throws {
        let model = try await review()
        let id = try #require(model.rows.first?.id)
        #expect(model.keepableSpelling(of: id) == "Nota")
    }

    /// Keeping `Nota` writes it into the pattern, so the name with `Factuur` is the one
    /// repaired now.
    @Test func keepingTheWordMakesItTheRightOne() async throws {
        let model = try await review()
        let id = try #require(model.rows.first?.id)
        await model.keepSpelling(of: id)
        #expect(
            model.modules.first?.templateText
                == "{text} - {kind:Nota|Offerte|Aanslag|Brief|Contract}")
        #expect(model.rows.map(\.originalName) == ["Bakker - Factuur.pdf"])
        #expect(model.rows.first?.currentName == "Bakker - Nota.pdf")
    }
}
