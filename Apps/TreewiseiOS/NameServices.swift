import Foundation
import TreewiseCore
import TreewiseFileNamePatternsModule
import TreewiseFileSystem
import TreewiseModuleInterface
import TreewiseUI

/// What the name proposals and folder templates share across the app (ADR 0129): the free
/// module, run inside the app, and the stores of the folders' name settings and of the
/// templates. A UI test's run keeps them apart from the real ones, in its own folder.
@MainActor
enum NameServices {
    /// The free module and no other: the iPad links it directly, not the catalog an
    /// official build fills with the paid ones too.
    static let moduleHost = InProcessModuleHost(modules: [FileNamePatternsModule()])
    static let folderSettings = FolderSettingsStore(directory: directory)
    static let templates = FolderTemplateStore(
        directory: directory.appendingPathComponent("Templates", isDirectory: true))
    /// The patterns and templates kept for the folders shown, for their marks (ADR 0210).
    static let folderPatterns = FolderPatterns(
        store: folderSettings, templates: { templateList.templates })
    /// The templates as Settings' Templates tab lists and edits them (ADR 0143).
    static let templateList = makeTemplateList()

    private static func makeTemplateList() -> FolderTemplatesModel {
        let list = FolderTemplatesModel(store: templates)
        list.onChange = { folderPatterns.lookAgain() }
        list.willDelete = { await keepPatterns(ofFoldersFollowing: $0) }
        list.didRestore = { await folderSettings.dropCopies(of: [$0]) }
        return list
    }

    /// The folders that follow a deleted template keep its patterns (ADR 0198).
    private static func keepPatterns(ofFoldersFollowing template: FolderTemplate) async {
        for (root, kept) in await folderSettings.allSettings()
        where kept.madeFrom.contains(template.id) {
            await keepPatterns(below: FileItem.ID(root), of: template)
        }
    }

    /// Reads the templates and lets each folder given a copy of its template's pattern follow
    /// it (ADR 0198).
    static func loadTemplates() async {
        await templateList.load()
        await folderSettings.dropCopies(of: templateList.templates)
    }

    /// Gives the folders below `root` that follow `template` its patterns as their own.
    static func keepPatterns(below root: FileItem.ID, of template: FolderTemplate) async {
        await folderSettings.keepPatterns(
            below: root, of: template,
            isThere: { FileManager.default.fileExists(atPath: $0.rawValue) })
    }
    /// The structure Copy Structure copied, for Paste Structure… in any window (ADR 0099).
    static let templateState = FolderTemplatesState()
    /// The templates the folders shown were made from, for Made from ▸ (ADR 0141).
    static let templateOriginsShown = TemplateOriginsShown()

    /// What remembers the templates a folder was made from (ADR 0141), for `browser`'s
    /// folders; the iPad has no template bar.
    static func templateOrigins(for browser: BrowserState) -> TemplateBarModel {
        TemplateBarModel(
            fileSystem: browser.fileSystem, settings: folderSettings, templates: templates)
    }

    /// Where the folder settings, the templates and the sync's own files are kept.
    static var settingsDirectory: URL { directory }

    /// Where the folder settings and templates are kept.
    private static var directory: URL {
        TestRun.current?.folder.appendingPathComponent("Settings", isDirectory: true)
            ?? FolderSettingsStore.defaultDirectory
    }
}
