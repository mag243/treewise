import Foundation
import Testing
import TreewiseCore
import TreewiseFileSystem
import TreewiseTestSupport

/// The patterns kept for folders, read without changing anything (ADR 0195).
@Suite struct KeptPatternsStoreTests {
    private let root: TempDirectory
    private let store: FolderSettingsStore
    private let settings = FolderSettings(
        enabledModules: ["a", "b"], templates: ["b": "Payslip {date}"])

    init() throws {
        root = try TempDirectory()
        try root.makeFolder("private")
        store = FolderSettingsStore(directory: root.url("private"))
    }

    @Test func givesOnlyTheFoldersWithAPattern() async throws {
        let kept = try root.makeFolder("Payslips").path
        let plain = try root.makeFolder("Photos").path
        let reviewed = try root.makeFolder("Reviewed").path
        await store.save(settings, forFolderAt: kept)
        await store.save(
            FolderSettings(enabledModules: ["a"], templates: [:]), forFolderAt: reviewed)
        #expect(
            await store.keptPatterns(ofFoldersAt: [kept, plain, reviewed])
                == [kept: "Payslip {date}"])
    }

    @Test func findsAFolderThatMovedOutsideTreewise() async throws {
        let old = try root.makeFolder("Payslips")
        await store.save(settings, forFolderAt: old.path)
        let new = root.url("Salary")
        try FileManager.default.moveItem(at: old, to: new)
        #expect(await store.keptPatterns(ofFoldersAt: [new.path]) == [new.path: "Payslip {date}"])
    }

    @Test func anotherFolderAtTheSamePathHasNone() async throws {
        let folder = try root.makeFolder("Payslips")
        await store.save(settings, forFolderAt: folder.path)
        try FileManager.default.removeItem(at: folder)
        try root.makeFolder("Payslips")
        #expect(await store.keptPatterns(ofFoldersAt: [folder.path]).isEmpty)
    }

    @Test func tellsWhenSettingsAreKept() async throws {
        let path = try root.makeFolder("Payslips").path
        var saves = await store.saves().makeAsyncIterator()
        await store.save(settings, forFolderAt: path)
        #expect(await saves.next() != nil)
    }
}
