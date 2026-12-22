import Foundation
import Testing
import TreewiseCore
import TreewiseFileNamePatternsModule
import TreewiseFileSystem
import TreewiseModuleInterface
import TreewiseTestSupport

@testable import TreewiseUI

/// A pattern recognized in a folder becomes the folder's own once names are given with it,
/// and is not recognized again unless the user asks (ADR 0195).
@MainActor
@Suite struct KeptPatternTests {
    private static let patterns = "me.m-domain.treewise.file-name-patterns"
    private static let scans = 6
    private let root: TempDirectory
    private let host = InProcessModuleHost(modules: [FileNamePatternsModule()])
    private let store = MemoryFolderSettings()

    init() throws {
        root = try TempDirectory()
        try root.makeFolder("Papers")
        for number in 0..<Self.scans {
            try root.makeFile("Papers/Scan \(number).txt", contents: "Scan")
        }
    }

    private func id(_ path: String) -> FileItem.ID { FileItem.ID(root.url(path).path) }

    private func browser() async -> BrowserState {
        let runner = FileOperationRunner(
            locations: .init(
                home: root.url, applications: root.url("Applications"), mountedVolumes: { [] }))
        return await makeBrowser(fileSystem: runner, at: id("Papers"))
    }

    /// A review of `names` in Papers, read.
    private func review(of names: [String], in browser: BrowserState) async throws
        -> NameReviewModel
    {
        let fileSystem = LocalFileSystem()
        var items: [FileItem] = []
        for name in names { items.append(try await fileSystem.item(at: id("Papers/" + name))) }
        let folder = try await fileSystem.item(at: id("Papers"))
        let review = try #require(
            await browser.makeNameReview(of: items, in: folder, host: host, store: store))
        await review.start()
        await review.waitUntilRead()
        return review
    }

    private var kept: String? {
        get async {
            await store.settings(forFolderAt: id("Papers").rawValue)?.templates[Self.patterns]
        }
    }

    @Test func renamingWithARecognizedPatternKeepsIt() async throws {
        try root.makeFile("Papers/letter.txt", contents: "Scan")
        let browser = await browser()
        let review = try await review(of: ["letter.txt"], in: browser)
        let recognized = try #require(review.modules.first { $0.id == Self.patterns }?.templateText)
        let entry = try #require(review.session?.entries.first)
        #expect(review.approve(entry.id) == nil)
        await review.apply()
        #expect(review.outcome?.renamed.isEmpty == false)
        #expect(await kept == recognized)
    }

    @Test func cancellingKeepsNothing() async throws {
        try root.makeFile("Papers/letter.txt", contents: "Scan")
        _ = try await review(of: ["letter.txt"], in: await browser())
        #expect(await kept == nil)
    }

    /// A folder whose names all fit keeps its pattern without a file renamed.
    @Test func aRecognizedPatternIsOfferedToKeepUntilItIs() async throws {
        let browser = await browser()
        let review = try await review(of: ["Scan 0.txt"], in: browser)
        let module = try #require(review.modules.first { $0.id == Self.patterns })
        #expect(module.origin == .derived)
        #expect(review.offersKeepingSettings)
        await review.keepSettings()
        #expect(await kept == module.templateText)
        #expect(!review.offersKeepingSettings)
        let again = try await self.review(of: ["Scan 0.txt"], in: browser)
        #expect(!again.offersKeepingSettings)
    }

    @Test func renamingIsOfferedInsteadOnceANameIsApproved() async throws {
        try root.makeFile("Papers/letter.txt", contents: "Scan")
        let review = try await review(of: ["letter.txt"], in: await browser())
        #expect(review.offersKeepingSettings)
        let entry = try #require(review.session?.entries.first)
        #expect(review.approve(entry.id) == nil)
        #expect(!review.offersKeepingSettings)
    }

    /// The pattern says whether it is the folder's already: recognized, kept, or changed and
    /// not kept yet, whoever thought of it (ADR 0195).
    @Test func thePatternSaysWhetherItIsKept() async throws {
        let browser = await browser()
        let review = try await review(of: ["Scan 0.txt"], in: browser)
        func origin(_ review: NameReviewModel) throws -> String {
            NameReviewText.origin(of: try #require(review.modules.first { $0.id == Self.patterns }))
        }
        #expect(try origin(review) == "recognized in this folder")
        await review.keepSettings()
        #expect(try origin(review) == "kept for this folder")
        let again = try await self.review(of: ["Scan 0.txt"], in: browser)
        #expect(try origin(again) == "kept for this folder")
        let kept = try #require(await kept)
        await again.setTemplate(Self.patterns, to: "Mine {text}")
        #expect(try origin(again) == "changed by you")
        await again.setTemplate(Self.patterns, to: kept)
        #expect(try origin(again) == "kept for this folder")
        await again.setTemplate(Self.patterns, to: "Mine {text}")
        await again.keepSettings()
        #expect(try origin(again) == "kept for this folder")
    }

    /// Files of another shape that come in later do not change the folder's pattern.
    @Test func aKeptPatternIsNotRecognizedAgain() async throws {
        try root.makeFile("Papers/letter.txt", contents: "Scan")
        let browser = await browser()
        let first = try await review(of: ["letter.txt"], in: browser)
        let entry = try #require(first.session?.entries.first)
        _ = first.approve(entry.id)
        await first.apply()
        let pattern = try #require(await kept)
        for number in 0..<Self.scans * 2 {
            try root.makeFile("Papers/Note \(number) draft.txt", contents: "Scan")
        }
        let later = try await review(of: ["Note 0 draft.txt"], in: browser)
        #expect(later.modules.first { $0.id == Self.patterns }?.templateText == pattern)
    }

    /// Smart Filing names a file by the pattern recognized for the folder, and keeps none:
    /// only Suggest Names, where the user sees the pattern, does (ADR 0195).
    @Test func filingKeepsNoPattern() async throws {
        try root.makeFolder("Inbox")
        try root.makeFile("Inbox/letter.txt", contents: "Scan")
        let browser = await browser()
        let item = try await LocalFileSystem().item(at: id("Inbox/letter.txt"))
        let papers = SmartFilingDestination(
            root: FileItem.ID(root.url.path), path: ["Papers"], isNew: false, year: nil, share: 1,
            documents: Self.scans, documentsOfSender: 0)
        let proposal = SmartFilingProposal(
            item: item, sureness: .ofOne, destinations: [papers], sender: nil)
        let review = SmartFilingReviewModel([proposal]) { [host, store] items, destination in
            await browser.namingWhenFiled(items, in: destination, host: host, store: store)
        }
        await review.start()
        #expect(review.pattern(of: papers) != nil)
        let result = await browser.file(
            review.moves, resolver: ScriptedResolver(), undoManager: nil, giving: store)
        #expect(result?.items.count == 1)
        #expect(await kept == nil)
    }
}
