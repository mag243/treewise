import Foundation
import Testing
import TreewiseCore
import TreewiseModuleInterface
import TreewiseTestSupport
import TreewiseUI

/// Why a proposed name has gaps, and a folder that leaves out the fields no add-on that
/// works fills (ADR 0159).
@MainActor
@Suite struct NameReviewGapReasonTests {
    /// Names only, as the free add-on.
    private static let names = AddOnDescription(
        id: "names", contentTypes: ["public.item"], neededContent: [],
        fields: [.init(name: "date", kind: .date), .init(name: "text", kind: .text)],
        defaultTemplate: Self.pattern, name: "Names")
    /// Reads contents, as Advanced File Name Patterns will.
    private static let contents = AddOnDescription(
        id: "contents", contentTypes: ["public.item"], neededContent: [],
        fields: [
            .init(name: "date", kind: .date), .init(name: "text", kind: .text),
            .init(name: "sender", kind: .text), .init(name: "number", kind: .number),
        ],
        defaultTemplate: Self.pattern, isFree: false, name: "Contents")
    private static let pattern = "{date:yyyy.MM.dd} {text} - {sender} - {number}"
    private static let date = NameTemplate.Value.date(year: 2026, month: 3, day: 12)
    private static let item: FileItem.ID = "Docs/scan0042.pdf"

    private let fileSystem = ChangingFileSystem()

    init() async throws {
        let volume = try await fileSystem.item(at: "documents").volume
        fileSystem.add(
            FileItem(id: "Docs", name: "Docs", kind: .folder, parentID: "documents", volume: volume)
        )
        fileSystem.add(
            FileItem(
                id: Self.item, name: "scan0042.pdf", kind: .file, parentID: "Docs", volume: volume))
    }

    private func model(_ host: ScriptedModuleHost, store: MemoryFolderSettings = .init())
        async throws -> NameReviewModel
    {
        let folder = try await fileSystem.item(at: "Docs")
        let model = NameReviewModel(
            folder: folder, scope: .wholeFolder, selection: [],
            dependencies: .init(
                operations: fileSystem, host: host, store: store,
                defaultPattern: "{text}", addOns: AddOnPreferences(),
                makeRequest: { item, _ in
                    NameRequest(
                        id: item.id.rawValue, name: item.name, contentType: "com.adobe.pdf",
                        byteCount: nil, created: nil, modified: nil, suggestedDate: nil,
                        siblingNames: [])
                }))
        await model.start()
        await model.waitUntilRead()
        return model
    }

    /// The names add-on works; the one reading contents is there but not tried.
    private func namesOnly() -> ScriptedModuleHost {
        let host = ScriptedModuleHost(
            modules: [Self.names, Self.contents],
            answers: [
                "names": .success([["date": Self.date, "text": .text("x")]]),
                "contents": .success([["date": Self.date, "text": .text("x")]]),
            ])
        host.setLicenceState(.notTried, for: "contents")
        return host
    }

    private func entry(_ model: NameReviewModel) -> NameProposalSession.Entry? {
        model.session?.entry(Self.item)
    }

    @Test func saysWhichAddOnFillsTheOpenFields() async throws {
        let model = try await model(namesOnly())
        let entry = try #require(self.entry(model))
        #expect(entry.currentName == "2026.03.12 x - ▮ - ▮.pdf")
        #expect(
            model.gapReasons(of: entry) == [
                .filledByAddOnThatIsOff(["sender", "number"], "Contents")
            ])
    }

    @Test func saysAFieldWasNotFoundWhenTheAddOnThatFillsItWorks() async throws {
        let host = ScriptedModuleHost(
            modules: [Self.contents],
            answers: [
                "contents": .success([
                    ["date": Self.date, "text": .text("x"), "number": .text("F1")]
                ])
            ])
        host.setLicenceState(.licensed(licensee: "Owner"), for: "contents")
        let model = try await model(host)
        let entry = try #require(self.entry(model))
        #expect(entry.currentName == "2026.03.12 x - ▮ - F1.pdf")
        #expect(model.gapReasons(of: entry) == [.notFound(["sender"])])
    }

    /// A field the add-on takes from the name, not the document, does not claim the
    /// document was read for it.
    @Test func saysAFieldOutsideTheDocumentHasNoValue() async throws {
        let host = ScriptedModuleHost(
            modules: [Self.contents],
            answers: [
                "contents": .success([
                    ["date": Self.date, "sender": .text("Acme"), "number": .text("F1")]
                ])
            ])
        host.setLicenceState(.licensed(licensee: "Owner"), for: "contents")
        let model = try await model(host)
        let entry = try #require(self.entry(model))
        #expect(entry.currentName == "2026.03.12 ▮ - Acme - F1.pdf")
        #expect(model.gapReasons(of: entry) == [.noValue(["text"])])
    }

    @Test func leavesOutTheFieldsNoWorkingAddOnFills() async throws {
        let store = MemoryFolderSettings()
        let model = try await model(namesOnly(), store: store)
        await model.leaveOutUnfilledFields(true)
        let entry = try #require(self.entry(model))
        #expect(entry.currentName == "2026.03.12 x.pdf")
        #expect(model.leavesOutUnfilledFields)
        #expect(model.leftOutFields(of: entry) == ["sender", "number"])
        await model.keepSettings()
        #expect(await store.settings(forFolderAt: "Docs")?.leavesOutUnfilledFields == true)
    }

    @Test func showsThemAsGapsAgain() async throws {
        let model = try await model(namesOnly())
        await model.leaveOutUnfilledFields(true)
        await model.leaveOutUnfilledFields(false)
        #expect(entry(model)?.currentName == "2026.03.12 x - ▮ - ▮.pdf")
    }

    /// The folder's checkbox shows only where the pattern holds such a field.
    @Test func offersLeavingOutOnlyWhereThePatternHoldsSuchAField() async throws {
        let model = try await model(namesOnly())
        #expect(model.mayLeaveOutUnfilledFields)
        await model.setTemplate("names", to: "{date:yyyy.MM.dd} {text}")
        #expect(!model.mayLeaveOutUnfilledFields)
    }
}
