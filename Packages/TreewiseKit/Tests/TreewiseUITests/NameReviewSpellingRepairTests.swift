import Foundation
import Testing
import TreewiseCore
import TreewiseModuleInterface
import TreewiseTestSupport

@testable import TreewiseUI

/// A name that fits the folder's pattern with a typo in its sender gets a row above the line
/// that spells it as its document does (ADR 0169). Every name here is made up.
@MainActor
@Suite struct NameReviewSpellingRepairTests {
    private static let contents = AddOnDescription(
        id: "contents", contentTypes: ["public.item"], neededContent: [.text],
        fields: [.init(name: "sender", kind: .text), .init(name: "text", kind: .text)],
        defaultTemplate: "{text}", isFree: false, name: "Contents",
        contentReadTypes: ["com.adobe.pdf"])
    private static let typo = "Acme Kabl - Invoice.pdf"
    private static let files = [typo, "Acme Kabel - Cake.pdf", "Acme Kabel - Quote.pdf"]

    private let fileSystem = ChangingFileSystem()
    private let store = MemoryFolderSettings()
    private let recognition = RecognitionBox()

    /// The Recognition list a review reads and keeps a sender's spelling in.
    @MainActor private final class RecognitionBox {
        var list = RecognitionList()
    }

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

    /// A review whose add-on recognizes `{sender} - {text}` once it reads that every
    /// document's sender is `Acme Kabel`.
    private func review() async throws -> NameReviewModel {
        let host = ScriptedModuleHost(
            modules: [Self.contents], answers: ["contents": .success([[:]])])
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
                recognition: { [recognition] in recognition.list },
                keepSender: { [recognition] document, names in
                    recognition.list.setSender(inDocument: document, inNames: names)
                },
                readsContents: { true }))
        await model.start()
        await model.waitUntilRead()
        return model
    }

    @Test func showsARepairAboveTheLineForAFittingNameWithATypo() async throws {
        let model = try await review()
        #expect(model.rows.map(\.originalName) == [Self.typo])
        #expect(model.rows.first?.currentName == "Acme Kabel - Invoice.pdf")
        #expect(model.hiddenRows.count == 2)
    }

    @Test func approveAllLeavesTheRepairOut() async throws {
        let model = try await review()
        model.approveAll()
        #expect(model.rows.first?.state == .pending)
    }

    /// Approve Repairs takes the repairs Approve All leaves out (ADR 0170).
    @Test func approveRepairsApprovesTheSpellingRepair() async throws {
        let model = try await review()
        #expect(model.rows.first?.currentRepair == .spelling)
        #expect(model.hasRepairsToApprove)
        model.approveRepairs()
        #expect(model.rows.first?.state == .approved)
        #expect(!model.hasRepairsToApprove)
    }

    /// A pattern whose sender and rest no separator parts says so, as no repair can find
    /// where the sender ends (ADR 0170).
    @Test func aPatternWithTwoTextFieldsRunTogetherNamesThem() async throws {
        let model = try await review()
        #expect(model.modules.first?.fieldsRunTogether == nil)
        await model.setTemplate("contents", to: "{sender} {text}")
        #expect(
            model.modules.first?.fieldsRunTogether.map { [$0.first, $0.second] } == [
                "sender", "text",
            ])
    }

    @Test func theSenderAsTheNameWritesItCanBeKept() async throws {
        let model = try await review()
        let id = try #require(model.rows.first?.id)
        #expect(model.keepableSpelling(of: id) == "Acme Kabl")
    }

    /// Keeping `Acme Kabl` makes it the right spelling, so the names that write the
    /// document's `Acme Kabel` are the ones repaired now (ADR 0171).
    @Test func keepingTheSendersSpellingMakesItTheRightOne() async throws {
        let model = try await review()
        let id = try #require(model.rows.first?.id)
        await model.keepSpelling(of: id)
        #expect(recognition.list.senders == [.init(inDocument: "Acme Kabel", inNames: "Acme Kabl")])
        #expect(
            Set(model.rows.map(\.originalName)) == [
                "Acme Kabel - Cake.pdf", "Acme Kabel - Quote.pdf",
            ])
        #expect(model.rows.allSatisfy { $0.currentName?.hasPrefix("Acme Kabl - ") == true })
    }

    @Test func aSkippedRepairIsNotOfferedAgain() async throws {
        let first = try await review()
        let id = try #require(first.rows.first?.id)
        first.skip(id)
        await first.savingDeclinedRepair?.value
        #expect(first.rows.first?.state == .skipped)
        let again = try await review()
        #expect(again.rows.isEmpty)
    }

    @Test func aRepairSkippedAndTakenBackIsOfferedAgain() async throws {
        let first = try await review()
        let id = try #require(first.rows.first?.id)
        first.skip(id)
        await first.savingDeclinedRepair?.value
        first.undecide(id)
        await first.savingDeclinedRepair?.value
        let again = try await review()
        #expect(again.rows.map(\.originalName) == [Self.typo])
    }
}
