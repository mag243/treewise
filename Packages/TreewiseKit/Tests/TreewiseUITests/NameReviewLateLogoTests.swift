import Foundation
import Testing
import TreewiseCore
import TreewiseModuleInterface
import TreewiseTestSupport
import TreewiseUI

/// The overview never waits for a logo (ADR 0163): it shows what the text gives at once,
/// reads the logos after every file's text, and a sender from a logo joins a row only
/// while the user has not touched it.
@MainActor
@Suite struct NameReviewLateLogoTests {
    private static let logoReader = AddOnDescription(
        id: "contents", contentTypes: ["public.item"], neededContent: [.text, .pictureText],
        fields: [.init(name: "sender", kind: .text)], defaultTemplate: "Co {sender}",
        isFree: false, name: "Contents", contentReadTypes: ["com.adobe.pdf"])
    /// An add-on that reads names only, off until a test turns it on.
    private static let nameReader = AddOnDescription(
        id: "names", contentTypes: ["public.item"], neededContent: [],
        fields: [.init(name: "text", kind: .text)], defaultTemplate: "N {text}", isFree: true,
        name: "Names")
    /// How often a test lets the overview's other work run before it looks again.
    private static let yields = 10_000
    private static let first: FileItem.ID = "Docs/first.pdf"
    private static let second: FileItem.ID = "Docs/second.pdf"
    /// A third file, beyond the two read at once, so a logo read between texts shows.
    private static let third: FileItem.ID = "Docs/third.pdf"
    private static let fromLogo: [String: NameTemplate.Value] = [
        "sender": .text("Gemeente Broekhoven")
    ]

    /// What the test does when the overview asks for a logo, before it gets it.
    @MainActor
    private final class LogoHook {
        var model: NameReviewModel?
        var onLogo: (@MainActor (NameReviewModel) async -> Void)?
        /// Whether the other add-on was asked while a logo waited.
        var namesAskedMeanwhile = false
        func logoAsked() async { if let model { await onLogo?(model) } }
    }

    private let fileSystem = ChangingFileSystem()
    private let cache = MemoryContentValues()
    private let askedKinds = AskedKinds()
    private let hook = LogoHook()

    init() async throws {
        let volume = try await fileSystem.item(at: "documents").volume
        fileSystem.add(
            FileItem(id: "Docs", name: "Docs", kind: .folder, parentID: "documents", volume: volume)
        )
        for id in [Self.first, Self.second, Self.third] {
            fileSystem.add(
                FileItem(
                    id: id, name: String(id.rawValue.dropFirst(5)), kind: .file,
                    parentID: "Docs", volume: volume))
        }
    }

    private func host() -> ScriptedModuleHost {
        let host = ScriptedModuleHost(
            modules: [Self.logoReader, Self.nameReader],
            answers: ["contents": .success([[:]]), "names": .success([["text": .text("x")]])])
        host.setLogoContentValues(Self.fromLogo, for: "contents")
        return host
    }

    private func review(_ host: ScriptedModuleHost) async throws -> NameReviewModel {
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
                makeContentRequest: makeContentRequest,
                contentValues: cache, recognition: { RecognitionList() },
                readsContents: { true }, preferredLanguages: { ["nl-NL"] }))
        hook.model = model
        await model.start()
        await model.waitUntilRead()
        return model
    }

    private var makeContentRequest: NameReviewDependencies.MakeContentRequest {
        let askedKinds = askedKinds
        let hook = hook
        return { item, kinds, _ in
            askedKinds.kinds.withLock { $0.append(kinds) }
            let logo = kinds.contains(.pictureText)
            if logo { await hook.logoAsked() }
            return ContentRequest(
                id: item.id.rawValue, contentType: "com.adobe.pdf", byteCount: nil,
                created: nil, modified: nil,
                content: ModuleContent(text: "Advies", pictureText: logo ? ["GEMEENTE"] : nil))
        }
    }

    private func fieldRequests(_ host: ScriptedModuleHost, for id: FileItem.ID) -> [NameRequest] {
        host.requests.filter { $0.id == id.rawValue }
    }

    @Test func readsEveryFilesTextBeforeAnyLogo() async throws {
        _ = try await review(host())
        let logos = askedKinds.kinds.withLock { $0 }.map { $0.contains(.pictureText) }
        #expect(logos == [false, false, false, true, true, true])
    }

    @Test func showsTheTextsValuesFirstAndTheLogosSenderAfter() async throws {
        let host = host()
        _ = try await review(host)
        let asked = fieldRequests(host, for: Self.first).map(\.contentValues)
        #expect(asked == [[:], Self.fromLogo])
    }

    @Test func aLateSenderLeavesARowTheUserTouchedAlone() async throws {
        hook.onLogo = { $0.skip(Self.first) }
        let host = host()
        _ = try await review(host)
        #expect(fieldRequests(host, for: Self.first).map(\.contentValues) == [[:]])
    }

    /// The row itself takes the logo's sender, though nothing selects it.
    @Test func aRowTakesTheLogosSender() async throws {
        let host = host()
        host.echoContentValues(of: "contents")
        let model = try await review(host)
        #expect(model.session?.entry(Self.second)?.currentName == "Co Gemeente Broekhoven.pdf")
    }

    /// A round that starts while the logos are read, as when an add-on is turned on, does
    /// not wait for them: loading the model can take many seconds.
    @Test func aNewRoundDoesNotWaitForTheLogos() async throws {
        let host = host()
        let hook = hook
        hook.onLogo = { model in
            guard !hook.namesAskedMeanwhile else { return }
            await model.setModule("names", on: true)
            for _ in 0..<Self.yields where host.askedOrder(of: "names").isEmpty {
                await Task.yield()
            }
            hook.namesAskedMeanwhile = !host.askedOrder(of: "names").isEmpty
        }
        _ = try await review(host)
        #expect(hook.namesAskedMeanwhile)
    }

    /// A logo read after the pattern changed proposes with the pattern of then.
    @Test func aLogoReadLaterTakesThePatternOfThen() async throws {
        hook.onLogo = { await $0.setTemplate("contents", to: "Co {sender} x") }
        let host = host()
        _ = try await review(host)
        #expect(fieldRequests(host, for: Self.first).last?.pattern == "Co {sender} x")
    }

    /// The logo's answer is kept, so the next overview has it at once.
    @Test func keepsTheLogosAnswerForTheNextReview() async throws {
        _ = try await review(host())
        let next = host()
        _ = try await review(next)
        #expect(next.contentRequests.isEmpty)
        #expect(fieldRequests(next, for: Self.first).map(\.contentValues) == [Self.fromLogo])
    }

    /// Stopped before its logo is read, a file keeps nothing, so the next overview reads
    /// its logo yet.
    @Test func keepsNothingOfAFileWhoseLogoWasNotRead() async throws {
        hook.onLogo = { $0.stop() }
        _ = try await review(host())
        #expect(await cache.isEmpty)
    }
}
