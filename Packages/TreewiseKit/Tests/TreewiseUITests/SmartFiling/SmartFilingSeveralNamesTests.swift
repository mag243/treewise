import Foundation
import Testing
import TreewiseCore
import TreewiseFileNamePatternsModule
import TreewiseFileSystem
import TreewiseModuleInterface
import TreewiseTestSupport

@testable import TreewiseUI

/// Several files filed into one folder get the names Suggest Names gives them together there,
/// counting on in the order of their names, never the same name twice (owner, 2026-12-21, ADR 0188).
@MainActor
@Suite struct SmartFilingSeveralNamesTests {
    /// 2027 holds a full year, 2028 half of one, so 2028's series goes on.
    private static let perYear = 12
    private static let inYear = 6
    private static let names = ["Payslip March.txt", "Payslip April.txt"]
    private let root: TempDirectory
    private let host = InProcessModuleHost(modules: [FileNamePatternsModule()])

    init() throws {
        root = try TempDirectory()
        try root.makeFolder("Inbox")
        for (year, count) in [(2027, Self.perYear), (2028, Self.inYear)] {
            try root.makeFolder("Papers/\(year)/Salary")
            for number in 0..<count {
                try root.makeFile("Papers/\(year)/Salary/Scan \(number).txt", contents: "Salary")
            }
        }
        for name in Self.names { try root.makeFile("Inbox/" + name, contents: "Salary") }
    }

    private func id(_ path: String) -> FileItem.ID { FileItem.ID(root.url(path).path) }

    private func browser() async -> BrowserState {
        let runner = FileOperationRunner(
            locations: .init(
                home: root.url, applications: root.url("Applications"), mountedVolumes: { [] }))
        return await makeBrowser(fileSystem: runner, at: id("Papers"))
    }

    private func inbox() async throws -> [FileItem] {
        var items: [FileItem] = []
        for name in Self.names {
            items.append(try await LocalFileSystem().item(at: id("Inbox/" + name)))
        }
        return items
    }

    /// The names filing gives the files in `path`, by the files' own names.
    private func filed(in path: [String], isNew: Bool = false, by browser: BrowserState)
        async throws -> [String: String]
    {
        let items = try await inbox()
        let destination = SmartFilingDestination(
            root: id("Papers"), path: path, isNew: isNew, year: Int(path[0]), share: 1,
            documents: Self.inYear, documentsOfSender: 0, isMadeByTemplate: isNew)
        let naming = await browser.namingWhenFiled(
            items, in: destination, host: host, store: MemoryFolderSettings())
        return Dictionary(
            uniqueKeysWithValues: items.map { ($0.name, naming.names[$0.id]?.text ?? "") })
    }

    /// The names Suggest Names gives the files together once they are copied into 2028's
    /// Salary, by the files' own names.
    private func suggested(by browser: BrowserState) async throws -> [String: String] {
        let fileSystem = LocalFileSystem()
        var copies: [FileItem] = []
        for name in Self.names {
            let path = "Papers/2028/Salary/" + name
            try FileManager.default.copyItem(at: root.url("Inbox/" + name), to: root.url(path))
            copies.append(try await fileSystem.item(at: id(path)))
        }
        let folder = try await fileSystem.item(at: id("Papers/2028/Salary"))
        let review = try #require(
            await browser.makeNameReview(
                of: copies, in: folder, host: host, store: MemoryFolderSettings()))
        await review.start()
        await review.waitUntilRead()
        return Dictionary(
            uniqueKeysWithValues: copies.map {
                ($0.name, review.nameByPattern(of: $0.id) ?? $0.name)
            })
    }

    @Test func severalFilesGetTheNamesSuggestNamesGivesThemTogether() async throws {
        let browser = await browser()
        let filed = try await filed(in: ["2028", "Salary"], by: browser)
        #expect(filed == ["Payslip April.txt": "Scan 6.txt", "Payslip March.txt": "Scan 7.txt"])
        #expect(filed == (try await suggested(by: browser)))
    }

    @Test func severalFilesInAFolderToBeMadeStartTheSeriesTogether() async throws {
        let filed = try await filed(in: ["2029", "Salary"], isNew: true, by: await browser())
        #expect(filed == ["Payslip April.txt": "Scan 0.txt", "Payslip March.txt": "Scan 1.txt"])
    }
}
