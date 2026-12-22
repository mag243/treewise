import Foundation
import Testing
import TreewiseCore
import TreewiseFileNamePatternsModule
import TreewiseFileSystem
import TreewiseModuleInterface
import TreewiseTestSupport

@testable import TreewiseUI

/// The pattern of a folder as the details pane says it (ADR 0195).
@MainActor
@Suite struct FolderPatternTests {
    private static let patterns = "me.m-domain.treewise.file-name-patterns"
    private let root: TempDirectory
    private let host = InProcessModuleHost(modules: [FileNamePatternsModule()])
    private let store = MemoryFolderSettings()

    init() throws {
        root = try TempDirectory()
        try root.makeFolder("Papers")
    }

    private var papers: FileItem.ID { FileItem.ID(root.url("Papers").path) }

    private func makeScans() throws {
        for number in 0..<6 {
            try root.makeFile("Papers/Scan \(number).txt", contents: "Scan")
        }
    }

    private func pattern() async -> FolderPattern? {
        let runner = FileOperationRunner(
            locations: .init(
                home: root.url, applications: root.url("Applications"), mountedVolumes: { [] }))
        let browser = await makeBrowser(fileSystem: runner, at: FileItem.ID(root.url.path))
        return await browser.pattern(ofFolder: papers, host: host, store: store)
    }

    @Test func aRecognizedPatternSaysSoAndIsNotKept() async throws {
        try makeScans()
        let pattern = try #require(await pattern())
        #expect(pattern.text?.contains("Scan") == true)
        #expect(pattern.origin == "recognized in this folder")
        #expect(await store.settings(forFolderAt: papers.rawValue) == nil)
    }

    @Test func aKeptPatternSaysSo() async throws {
        try makeScans()
        await store.save(
            FolderSettings(
                enabledModules: [Self.patterns], templates: [Self.patterns: "Paper {number}"]),
            forFolderAt: papers.rawValue)
        #expect(
            await pattern()
                == FolderPattern(text: "Paper {number}", origin: "kept for this folder"))
    }

    @Test func aFolderWithoutAPatternSaysWhy() async throws {
        try root.makeFile("Papers/Letter.txt", contents: "x")
        let pattern = try #require(await pattern())
        #expect(pattern.text == nil)
        #expect(pattern.origin.hasPrefix("no pattern yet"))
    }

    @Test func aFolderThatCannotBeReadSaysNothing() async throws {
        try FileManager.default.removeItem(at: root.url("Papers"))
        #expect(await pattern() == nil)
    }
}
