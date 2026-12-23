import Foundation
import Testing
import TreewiseCore
import TreewiseFileNamePatternsModule
import TreewiseFileSystem
import TreewiseModuleInterface
import TreewiseTestSupport

@testable import TreewiseUI

/// Why a folder has no pattern, said where a pattern would show: too few names besides the
/// files being named, or none to recognize (ADR 0194).
@MainActor
@Suite struct PatternReasonTests {
    private let root: TempDirectory
    private let host = InProcessModuleHost(modules: [FileNamePatternsModule()])

    init() throws {
        root = try TempDirectory()
        try root.makeFolder("Papers")
        try root.makeFolder("Inbox")
        for number in 0..<2 { try root.makeFile("Papers/Scan \(number).txt", contents: "Scan") }
    }

    private func id(_ path: String) -> FileItem.ID { FileItem.ID(root.url(path).path) }

    private func browser() async -> BrowserState {
        let runner = FileOperationRunner(
            locations: .init(
                home: root.url, applications: root.url("Applications"), mountedVolumes: { [] }))
        return await makeBrowser(fileSystem: runner, at: id("Papers"))
    }

    private static let tooFew =
        "no pattern yet: only 2 other names here, and a pattern needs at least \(PatternFit.minimumFits)"

    @Test func aSelectionSaysHowFewOtherNamesThereAre() async throws {
        for name in ["a.txt", "b.txt"] { try root.makeFile("Papers/" + name, contents: "x") }
        let fileSystem = LocalFileSystem()
        let selected = [
            try await fileSystem.item(at: id("Papers/a.txt")),
            try await fileSystem.item(at: id("Papers/b.txt")),
        ]
        let folder = try await fileSystem.item(at: id("Papers"))
        let review = try #require(
            await (await browser()).makeNameReview(
                of: selected, in: folder, host: host, store: MemoryFolderSettings()))
        await review.start()
        let module = try #require(review.modules.first)
        #expect(NameReviewText.origin(of: module).hasSuffix(Self.tooFew))
    }

    /// The files selected are not counted: beside one other name it says so in the singular.
    @Test(
        .tags(.localization), .needsCompiledStrings,
        arguments: [
            (["Scan 1.txt"], "only 1 other name here"),
            (["Scan 0.txt", "Scan 1.txt"], "no other names here"),
        ])
    func countsTheOtherNamesInWords(selected: [String], expected: String) async throws {
        let fileSystem = LocalFileSystem()
        var items: [FileItem] = []
        for name in selected { items.append(try await fileSystem.item(at: id("Papers/" + name))) }
        let folder = try await fileSystem.item(at: id("Papers"))
        let review = try #require(
            await (await browser()).makeNameReview(
                of: items, in: folder, host: host, store: MemoryFolderSettings()))
        await review.start()
        let module = try #require(review.modules.first)
        #expect(
            NameReviewText.origin(of: module).hasSuffix(
                "no pattern yet: \(expected), and a pattern needs at least \(PatternFit.minimumFits)"
            ))
    }

    @Test func filingSaysWhyAFolderHasNoPattern() async throws {
        try root.makeFile("Inbox/letter.txt", contents: "x")
        let item = try await LocalFileSystem().item(at: id("Inbox/letter.txt"))
        let papers = SmartFilingDestination(
            root: FileItem.ID(root.url.path), path: ["Papers"], isNew: false, year: nil,
            share: 1, documents: 2, documentsOfSender: 0)
        let naming = await (await browser()).namingWhenFiled(
            [item], in: papers, host: host, store: MemoryFolderSettings())
        #expect(naming.pattern == nil)
        #expect(naming.withoutPattern == Self.tooFew)
    }
}
