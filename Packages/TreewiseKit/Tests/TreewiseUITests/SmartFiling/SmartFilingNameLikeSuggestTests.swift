import Foundation
import Testing
import TreewiseCore
import TreewiseFileNamePatternsModule
import TreewiseFileSystem
import TreewiseModuleInterface
import TreewiseTestSupport

@testable import TreewiseUI

/// Filing names a file as Suggest Names would once it is in the folder, with the files there
/// (ADR 0188).
@MainActor
@Suite struct SmartFilingNameLikeSuggestTests {
    private static let perYear = 12
    private let root: TempDirectory
    private let host = InProcessModuleHost(modules: [FileNamePatternsModule()])

    init() throws {
        root = try TempDirectory()
        try root.makeFolder("Inbox")
        for year in [2027, 2028] {
            try root.makeFolder("Papers/\(year)/Salary")
            for number in 0..<Self.perYear {
                try root.makeFile("Papers/\(year)/Salary/Scan \(number).txt", contents: "Salary")
            }
        }
    }

    private func id(_ path: String) -> FileItem.ID { FileItem.ID(root.url(path).path) }

    /// The name Suggest Names leaves the file with once it is copied into the folder: the
    /// name it proposes where that can be used, else the one it has.
    private func suggested(_ name: String, in browser: BrowserState) async throws -> String {
        let path = "Papers/2028/Salary/" + name
        try FileManager.default.copyItem(at: root.url("Inbox/" + name), to: root.url(path))
        let fileSystem = LocalFileSystem()
        let copy = try await fileSystem.item(at: id(path))
        let folder = try await fileSystem.item(at: id("Papers/2028/Salary"))
        let review = try #require(
            await browser.makeNameReview(
                of: [copy], in: folder, host: host, store: MemoryFolderSettings()))
        await review.start()
        await review.waitUntilRead()
        guard let proposed = review.session?.entries.first?.currentProposal?.name,
            !proposed.contains(NameTemplate.gap), review.conflicts[copy.id] == nil
        else { return name }
        return proposed
    }

    /// The name filing gives the file in 2028's Salary.
    private func filed(_ name: String, in browser: BrowserState) async throws -> String {
        let item = try await LocalFileSystem().item(at: id("Inbox/" + name))
        let destination = SmartFilingDestination(
            root: id("Papers"), path: ["2028", "Salary"], isNew: false, year: 2028, share: 1,
            documents: Self.perYear, documentsOfSender: 0)
        return await browser.namingWhenFiled(
            [item], in: destination, host: host, store: MemoryFolderSettings()
        ).names[item.id]?.text ?? ""
    }

    private func browser() async -> BrowserState {
        let runner = FileOperationRunner(
            locations: .init(
                home: root.url, applications: root.url("Applications"), mountedVolumes: { [] }))
        return await makeBrowser(fileSystem: runner, at: id("Papers"))
    }

    @Test(arguments: ["Payslip March.txt", "letter 1.txt"], [true, false])
    func filingNamesTheFileAsSuggestNamesDoes(_ name: String, isYearFull: Bool) async throws {
        if !isYearFull {
            for number in Self.perYear / 2..<Self.perYear {
                try FileManager.default.removeItem(
                    at: root.url("Papers/2028/Salary/Scan \(number).txt"))
            }
        }
        try root.makeFile("Inbox/" + name, contents: "Salary")
        let browser = await browser()
        let filed = try await filed(name, in: browser)
        #expect(filed == (try await suggested(name, in: browser)))
    }

    /// The pattern the folder's names are recognized by, and the number it gives marked in
    /// the name, as Suggest Names shows them (ADR 0188).
    @Test func filingGivesTheFoldersPatternAndTheNamesParts() async throws {
        try halveTheYear()
        try root.makeFile("Inbox/Payslip March.txt", contents: "Salary")
        let item = try await LocalFileSystem().item(at: id("Inbox/Payslip March.txt"))
        let naming = await (await browser()).namingWhenFiled(
            [item], in: salary, host: host, store: MemoryFolderSettings())
        let name = try #require(naming.names[item.id])
        let pattern = try #require(naming.pattern)
        #expect(pattern.contains("{"), "\(pattern)")
        let marked = name.marks.map { (name.text as NSString).substring(with: $0.range) }
        #expect(marked == ["6"], "\(name.text) \(marked)")
    }

    /// A file whose own name has a word and a number does not turn the folder's word into
    /// text of its own: the folder's names say what its pattern is.
    @Test func theNameBeingGivenDoesNotChangeTheFoldersPattern() async throws {
        try halveTheYear()
        try root.makeFile("Inbox/letter 2.txt", contents: "Salary")
        let filed = try await filed("letter 2.txt", in: await browser())
        #expect(filed == "Scan \(Self.perYear / 2).txt")
    }

    /// Suggest Names for a selection keeps the folder's pattern too: the selected file's
    /// own name does not make it (ADR 0194).
    @Test func suggestingForASelectionKeepsTheFoldersPattern() async throws {
        try halveTheYear()
        try root.makeFile("Inbox/letter 2.txt", contents: "Salary")
        let suggested = try await suggested("letter 2.txt", in: await browser())
        #expect(suggested == "Scan \(Self.perYear / 2).txt")
    }

    /// A folder whose names show no pattern shows none, and its names no parts.
    @Test func aFolderWithoutAPatternGivesNone() async throws {
        try root.makeFolder("Papers/2028/Empty")
        try root.makeFile("Inbox/letter 1.txt", contents: "Salary")
        let item = try await LocalFileSystem().item(at: id("Inbox/letter 1.txt"))
        let empty = SmartFilingDestination(
            root: id("Papers"), path: ["2028", "Empty"], isNew: false, year: 2028, share: 1,
            documents: 0, documentsOfSender: 0)
        let naming = await (await browser()).namingWhenFiled(
            [item], in: empty, host: host, store: MemoryFolderSettings())
        #expect(naming.pattern == nil)
        #expect(naming.names[item.id] == SmartFilingNaming.Name("letter 1.txt"))
    }

    /// Names with the date a file came and the month before it: filing sees the distance and
    /// gives the month before the file's, also where that month is there already. Names with a
    /// month only go on from the last one. Each as Suggest Names does (ADR 0207).
    @Test(arguments: [
        (true, 7, "2028-07-03 Payroll 2028.06.txt", "{month:-1}"),
        (true, 6, "2028-06-03 Payroll 2028.05.txt", "{month:-1}"),
        (false, 6, "Payroll 2028.06.txt", "{month:next}"),
    ])
    func filingGivesTheMonthSuggestNamesGives(
        hasDates: Bool, month: Int, name: String, field: String
    ) async throws {
        for number in 0..<Self.perYear {
            try FileManager.default.removeItem(
                at: root.url("Papers/2028/Salary/Scan \(number).txt"))
        }
        for number in 1...5 {
            let came = hasDates ? "2028-0\(number + 1)-02 " : ""
            try makeFile(
                "Papers/2028/Salary/\(came)Payroll 2028.0\(number).txt", in: number + 1)
        }
        try makeFile("Inbox/Payslip.txt", in: month)
        let browser = await browser()
        let item = try await LocalFileSystem().item(at: id("Inbox/Payslip.txt"))
        let naming = await browser.namingWhenFiled(
            [item], in: salary, host: host, store: MemoryFolderSettings())
        #expect(naming.pattern?.contains(field) == true, "\(naming.pattern ?? "none")")
        #expect(naming.names[item.id]?.text == name)
        let isThere = hasDates && month == 6
        #expect(naming.names[item.id]?.periodNote == (isThere ? .alreadyThere("month") : nil))
        #expect(try await suggested("Payslip.txt", in: browser) == name)
    }

    /// Makes a file of the third of `month` in 2028.
    private func makeFile(_ path: String, in month: Int) throws {
        try root.makeFile(path, contents: "Salary")
        let date = try #require(
            Calendar(identifier: .gregorian).date(
                from: DateComponents(year: 2028, month: month, day: 3, hour: 12)))
        try FileManager.default.setAttributes(
            [.creationDate: date, .modificationDate: date], ofItemAtPath: root.url(path).path)
    }

    private var salary: SmartFilingDestination {
        SmartFilingDestination(
            root: id("Papers"), path: ["2028", "Salary"], isNew: false, year: 2028, share: 1,
            documents: Self.perYear, documentsOfSender: 0)
    }

    /// Takes the second half of 2028's files away, so its series can go on.
    private func halveTheYear() throws {
        for number in Self.perYear / 2..<Self.perYear {
            try FileManager.default.removeItem(
                at: root.url("Papers/2028/Salary/Scan \(number).txt"))
        }
    }

    /// A folder per year sees one year before, which shows no end, so a full year goes on
    /// however many years before ended alike (ADR 0193).
    @Test func aFullYearInAFolderPerYearGoesOn() async throws {
        try root.makeFolder("Papers/2026/Salary")
        for number in 0..<Self.perYear {
            try root.makeFile("Papers/2026/Salary/Scan \(number).txt", contents: "Salary")
        }
        try root.makeFile("Inbox/Payslip March.txt", contents: "Salary")
        let filed = try await filed("Payslip March.txt", in: await browser())
        #expect(filed == "Scan \(Self.perYear).txt")
    }
}
