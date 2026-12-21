import Foundation
import Testing
import TreewiseCore
import TreewiseFileNamePatternsModule
import TreewiseFileSystem
import TreewiseModuleInterface
import TreewiseTestSupport

@testable import TreewiseUI

/// Filing names a file as Suggest Names would once it is in the folder, with the files there
/// (owner, 2026-12-21).
@MainActor
@Suite struct SmartFilingNameLikeSuggestTests {
    private static let perYear = 12
    private let root: TempDirectory
    private let host = InProcessModuleHost(modules: [FileNamePatternsModule()])

    /// The name filing gives, and what Suggest Names shows with whether it can be used.
    private struct Names {
        let filed: String
        let suggested: String?
        let isUsable: Bool
    }

    init() throws {
        root = try TempDirectory()
        try root.makeFolder("Inbox")
        for year in [2027, 2028] {
            try root.makeFolder("Papers/\(year)/Salary")
            for number in 0..<Self.perYear {
                try root.makeFile("Papers/\(year)/Salary/Scan \(number).txt", contents: "Salary")
            }
        }
        try root.makeFile("Inbox/Payslip March.txt", contents: "Salary")
    }

    private func id(_ path: String) -> FileItem.ID { FileItem.ID(root.url(path).path) }

    /// What Suggest Names shows for the file copied into the folder: its name and whether
    /// it can be used, without a gap and not one the folder has already.
    private func suggested(in browser: BrowserState) async throws -> (String?, Bool) {
        try FileManager.default.copyItem(
            at: root.url("Inbox/Payslip March.txt"),
            to: root.url("Papers/2028/Salary/Payslip March.txt"))
        let fileSystem = LocalFileSystem()
        let copy = try await fileSystem.item(at: id("Papers/2028/Salary/Payslip March.txt"))
        let folder = try await fileSystem.item(at: id("Papers/2028/Salary"))
        let review = try #require(
            await browser.makeNameReview(
                of: [copy], in: folder, host: host, store: MemoryFolderSettings()))
        await review.start()
        await review.waitUntilRead()
        let entry = review.session?.entries.first
        let name = entry?.currentProposal?.name
        let isUsable =
            name.map { !$0.contains(NameTemplate.gap) } == true && review.conflicts[copy.id] == nil
        return (name, isUsable)
    }

    @Test func aYearNotFullNamesTheFileAsSuggestNamesDoes() async throws {
        for number in Self.perYear / 2..<Self.perYear {
            try FileManager.default.removeItem(
                at: root.url("Papers/2028/Salary/Scan \(number).txt"))
        }
        let names = try await bothNames()
        #expect(names.suggested == "Scan 6.txt")
        #expect(names.isUsable)
        #expect(names.filed == names.suggested)
    }

    @Test func aFullYearNamesTheFileAsSuggestNamesDoes() async throws {
        let names = try await bothNames()
        // The series is at its end: Suggest Names leaves a gap, and filing keeps the name.
        #expect(names.suggested == "Scan \(NameTemplate.gap).txt")
        #expect(!names.isUsable)
        #expect(names.filed == "Payslip March.txt")
    }

    /// The name filing gives the letter in 2028's Salary, and what Suggest Names shows for
    /// it once it is copied there.
    private func bothNames() async throws -> Names {
        let runner = FileOperationRunner(
            locations: .init(
                home: root.url, applications: root.url("Applications"), mountedVolumes: { [] }))
        let browser = await makeBrowser(fileSystem: runner, at: id("Papers"))
        let item = try await LocalFileSystem().item(at: id("Inbox/Payslip March.txt"))
        let destination = SmartFilingDestination(
            root: id("Papers"), path: ["2028", "Salary"], isNew: false, year: 2028, share: 1,
            documents: Self.perYear, documentsOfSender: 0)
        let filed = await browser.nameWhenFiled(
            item, in: destination, host: host, store: MemoryFolderSettings())
        let (suggested, isUsable) = try await suggested(in: browser)
        return Names(filed: filed, suggested: suggested, isUsable: isUsable)
    }
}
