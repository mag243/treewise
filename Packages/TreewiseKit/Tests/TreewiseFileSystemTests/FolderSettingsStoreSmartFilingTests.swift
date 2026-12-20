import Foundation
import Testing
import TreewiseCore
import TreewiseFileSystem
import TreewiseTestSupport

/// The folders Treewise learns from, among the folders' settings (ADR 0189).
@Suite struct FolderSettingsStoreSmartFilingTests {
    private let root: TempDirectory
    private let store: FolderSettingsStore

    init() throws {
        root = try TempDirectory()
        try root.makeFolder("private")
        store = FolderSettingsStore(directory: root.url("private"))
    }

    @Test func listsTheFoldersPointedAt() async throws {
        let path = try root.makeFolder("A").path
        let other = try root.makeFolder("B").path
        await store.setSmartFiling(SmartFilingSource(years: 2), forFolderAt: path)
        await store.save(
            FolderSettings(enabledModules: ["a"], templates: [:]), forFolderAt: other)
        let pointedAt = await store.foldersForSmartFiling()
        #expect(pointedAt.map(\.path) == [path])
        #expect(pointedAt.first?.source == SmartFilingSource(years: 2))
        #expect(pointedAt.first?.id == FolderSettingsStore.id(onFolderAt: path))
    }

    @Test func pointingAtAFolderKeepsItsOtherSettings() async throws {
        let path = try root.makeFolder("A").path
        let settings = FolderSettings(enabledModules: ["a"], templates: ["a": "{text}"])
        await store.save(settings, forFolderAt: path)
        await store.setSmartFiling(SmartFilingSource(), forFolderAt: path)
        #expect(await store.settings(forFolderAt: path)?.templates == ["a": "{text}"])
        await store.setSmartFiling(nil, forFolderAt: path)
        #expect(await store.settings(forFolderAt: path) == settings)
        #expect(await store.foldersForSmartFiling().isEmpty)
    }

    /// Once Treewise meets the folder at its new place, its id tells which one it is.
    @Test func aFolderRenamedElsewhereStaysTheSameOne() async throws {
        let path = try root.makeFolder("A").path
        await store.setSmartFiling(SmartFilingSource(), forFolderAt: path)
        let id = await store.foldersForSmartFiling().first?.id
        let renamed = root.url("Administration")
        try FileManager.default.moveItem(atPath: path, toPath: renamed.path)
        _ = await store.settings(forFolderAt: renamed.path)
        let after = await store.foldersForSmartFiling()
        #expect(after.map(\.path) == [renamed.path])
        #expect(after.first?.id == id)
    }
}
