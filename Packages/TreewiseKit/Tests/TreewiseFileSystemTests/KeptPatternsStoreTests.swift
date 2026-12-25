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
            await store.keptPatterns(ofFoldersAt: [kept, plain, reviewed]).mapValues(\.text)
                == [kept: "Payslip {date}"])
    }

    @Test func findsAFolderThatMovedOutsideTreewise() async throws {
        let old = try root.makeFolder("Payslips")
        await store.save(settings, forFolderAt: old.path)
        let new = root.url("Salary")
        try FileManager.default.moveItem(at: old, to: new)
        #expect(
            await store.keptPatterns(ofFoldersAt: [new.path]).mapValues(\.text)
                == [new.path: "Payslip {date}"])
    }

    /// The mark shows on a folder that has its template's pattern, too (ADR 0198).
    @Test func aFolderThatFollowsATemplateHasItsPattern() async throws {
        let year = try root.makeFolder("2026")
        let payslips = try root.makeFolder("2026/Payslips")
        let own = try root.makeFolder("2026/Bank")
        var linked = FolderSettings(enabledModules: [], templates: [:])
        linked.remember(madeFrom: "household")
        await store.save(linked, forFolderAt: year.path)
        await store.save(settings, forFolderAt: own.path)
        let names = FolderNameSettings(
            enabledModules: ["a"], moduleOrder: [], patterns: ["a": "{seq}"])
        let template = FolderTemplate(
            id: "household", name: "Household",
            root: FolderTree(
                name: "{year}",
                folders: [
                    FolderTree(name: "Payslips", names: names),
                    FolderTree(name: "Bank", names: names),
                ]))
        let found = await store.keptPatterns(
            ofFoldersAt: [year.path, payslips.path, own.path], following: [template])
        #expect(
            found == [
                payslips.path: KeptPattern(text: "{seq}", templateName: "Household"),
                own.path: KeptPattern(text: "Payslip {date}", templateName: nil),
            ])
    }

    /// Only the linked folder says its template, the one used last that is still there
    /// (ADR 0206).
    @Test func onlyTheLinkedFolderSaysItsTemplate() async throws {
        let year = try root.makeFolder("2026").path
        let payslips = try root.makeFolder("2026/Payslips").path
        var linked = settings
        for id in ["first", "household", "deleted"] { linked.remember(madeFrom: id) }
        await store.save(linked, forFolderAt: year)
        let tree = FolderTree(name: "{year}", folders: [FolderTree(name: "Payslips")])
        let templates = ["First", "Household"].map {
            FolderTemplate(id: $0.lowercased(), name: $0, root: tree)
        }
        let kept = await store.kept(ofFoldersAt: [year, payslips], following: templates)
        #expect(kept[year]?.followedTemplate == "Household")
        #expect(kept[year]?.pattern?.text == "Payslip {date}")
        #expect(kept[payslips] == nil)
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
