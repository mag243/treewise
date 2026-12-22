import Foundation
import Testing
import TreewiseCore
import TreewiseFileNamePatternsModule
import TreewiseFileSystem
import TreewiseModuleInterface
import TreewiseTestSupport

@testable import TreewiseUI

/// A folder still to be made has the pattern it will have: filing names a file there as
/// Suggest Names does once the folder is made and the file is in it (owner, 2026-12-21,
/// ADR 0189).
@MainActor
@Suite struct SmartFilingNewFolderNameTests {
    private static let perYear = 12
    private static let pattern = "Payslip {seq}"
    private let root: TempDirectory
    private let host = InProcessModuleHost(modules: [FileNamePatternsModule()])
    private let names = FolderNameSettings(
        enabledModules: [AddOnDescription.defaultModuleID], moduleOrder: [],
        patterns: [AddOnDescription.defaultModuleID: Self.pattern])

    init() throws {
        root = try TempDirectory()
        try root.makeFolder("Inbox")
        try root.makeFolder("Papers/2028/Salary")
        for number in 0..<Self.perYear {
            try root.makeFile("Papers/2028/Salary/Scan \(number).txt", contents: "Salary")
        }
        try root.makeFile("Inbox/Payslip March.txt", contents: "Salary")
    }

    private func id(_ path: String) -> FileItem.ID { FileItem.ID(root.url(path).path) }

    private func browser() async -> BrowserState {
        let runner = FileOperationRunner(
            locations: .init(
                home: root.url, applications: root.url("Applications"), mountedVolumes: { [] }))
        return await makeBrowser(fileSystem: runner, at: id("Papers"))
    }

    /// 2029's Salary, which a template makes, with `names` as the template's settings for it.
    private func destination(names: FolderNameSettings?) -> SmartFilingDestination {
        SmartFilingDestination(
            root: id("Papers"), path: ["2029", "Salary"], isNew: true, year: 2029, share: 1,
            documents: Self.perYear, documentsOfSender: 0, isMadeByTemplate: true,
            nameSettings: names)
    }

    /// The name Suggest Names leaves the file with once 2029's Salary is made with `names`
    /// and the file is copied in: the name it proposes where that can be used, else its own.
    private func suggested(names: FolderNameSettings?, in browser: BrowserState) async throws
        -> String
    {
        let name = "Payslip March.txt"
        try root.makeFolder("Papers/2029/Salary")
        let store = MemoryFolderSettings()
        if let given = names?.folderSettings(catalog: [AddOnDescription.defaultModuleID]) {
            await store.save(given, forFolderAt: id("Papers/2029/Salary").rawValue)
        }
        let path = "Papers/2029/Salary/" + name
        try FileManager.default.copyItem(at: root.url("Inbox/" + name), to: root.url(path))
        let fileSystem = LocalFileSystem()
        let copy = try await fileSystem.item(at: id(path))
        let folder = try await fileSystem.item(at: id("Papers/2029/Salary"))
        let review = try #require(
            await browser.makeNameReview(of: [copy], in: folder, host: host, store: store))
        await review.start()
        await review.waitUntilRead()
        return review.nameByPattern(of: copy.id) ?? name
    }

    private func filed(in destination: SmartFilingDestination, by browser: BrowserState)
        async throws -> String
    {
        let item = try await LocalFileSystem().item(at: id("Inbox/Payslip March.txt"))
        return await browser.namingWhenFiled(
            [item], in: destination, host: host, store: MemoryFolderSettings()
        ).names[item.id]?.text ?? ""
    }

    @Test(arguments: [true, false])
    func aFolderToBeMadeNamesTheFileAsSuggestNamesWillThere(templateHasNames: Bool)
        async throws
    {
        let names = templateHasNames ? names : nil
        let browser = await browser()
        let filed = try await filed(in: destination(names: names), by: browser)
        #expect(filed != "Payslip March.txt")
        #expect(filed == (try await suggested(names: names, in: browser)))
    }

    /// The series starts afresh in the new year, after a full one the year before.
    @Test func theSeriesStartsAfreshInTheNewYear() async throws {
        let filed = try await filed(in: destination(names: nil), by: await browser())
        #expect(filed == "Scan 0.txt")
    }

    /// Asking about a folder still to be made writes nothing, and makes no folder.
    @Test func askingAboutAFolderToBeMadeChangesNothing() async throws {
        let store = MemoryFolderSettings()
        let item = try await LocalFileSystem().item(at: id("Inbox/Payslip March.txt"))
        _ = await (await browser()).namingWhenFiled(
            [item], in: destination(names: names), host: host, store: store)
        #expect(await store.settings(forFolderAt: id("Papers/2029/Salary").rawValue) == nil)
        #expect(!FileManager.default.fileExists(atPath: root.url("Papers/2029").path))
    }

    /// Only the year before gives a pattern: with that year missing, the file keeps its name.
    @Test func withoutTheYearBeforeTheFileKeepsItsName() async throws {
        let destination = SmartFilingDestination(
            root: id("Papers"), path: ["2030", "Salary"], isNew: true, year: 2030, share: 1,
            documents: Self.perYear, documentsOfSender: 0, isMadeByTemplate: true)
        let filed = try await filed(in: destination, by: await browser())
        #expect(filed == "Payslip March.txt")
    }

    /// Filed into the folder it makes, a file leaves the template's pattern there, and the
    /// next file is named on in it, by a pattern no name there shows.
    @Test func theFolderFilingMadeNamesTheNextFileByItsTemplate() async throws {
        try root.makeFile("Inbox/Payslip April.txt", contents: "Salary")
        let names = FolderNameSettings(
            enabledModules: [AddOnDescription.defaultModuleID], moduleOrder: [],
            patterns: [AddOnDescription.defaultModuleID: "Loon {seq}"])
        let store = FolderSettingsStore(directory: root.url("private"))
        let browser = await browser()
        let catalog = Set(try await host.availableModules().map(\.id))
        let first = try await LocalFileSystem().item(at: id("Inbox/Payslip March.txt"))
        let new = destination(names: names)
        let firstName =
            await browser.namingWhenFiled([first], in: new, host: host, store: store)
            .names[first.id]?.text ?? ""
        let move = SmartFilingMove(
            item: first, root: new.root, path: new.path,
            name: ProposedName.diskName(fromShown: firstName), nameSettings: names)
        _ = await browser.file(
            [move], resolver: ScriptedResolver(), undoManager: nil, giving: store,
            catalog: catalog)
        let made = SmartFilingDestination(
            root: id("Papers"), path: ["2029", "Salary"], isNew: false, year: 2029, share: 1,
            documents: 1, documentsOfSender: 0)
        let second = try await LocalFileSystem().item(at: id("Inbox/Payslip April.txt"))
        let secondName =
            await browser.namingWhenFiled([second], in: made, host: host, store: store)
            .names[second.id]?.text ?? ""
        #expect(firstName.hasPrefix("Loon "))
        #expect(secondName.hasPrefix("Loon "))
        #expect(secondName != firstName)
    }

    /// A month's folder no template makes keeps the file's own name.
    @Test func aNewFolderNoTemplateMakesKeepsTheOwnName() async throws {
        let month = SmartFilingDestination(
            root: id("Papers"), path: ["2028", "Salary", "03"], isNew: true, year: 2028,
            share: 1, documents: Self.perYear, documentsOfSender: 0)
        let filed = try await filed(in: month, by: await browser())
        #expect(filed == "Payslip March.txt")
    }
}
