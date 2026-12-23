import AppKit
import TreewiseCore
import TreewiseFileSystem
import TreewiseModuleInterface
import TreewiseUI

/// What every window shares of folder structure templates (ADR 0099, ADR 0184): the saved
/// templates, and the names of the add-ons the build carries, for the name settings a
/// template keeps (ADR 0101). All of it is Treewise's own and in every build.
@MainActor
enum FolderTemplatesService {
    /// The saved templates.
    static let store = FolderTemplateStore(directory: LaunchOptions.folderTemplatesDirectory)
    /// The templates as menus, sheets and Settings show them.
    static let templates = FolderTemplatesModel(store: store)

    /// What changes while Treewise runs: the copied structure and the add-ons' names.
    static let state = FolderTemplatesState()

    /// The structure Copy Folder Structure copied (ADR 0099).
    static var copiedStructure: FolderTree? {
        get { state.copiedStructure }
        set { state.copiedStructure = newValue }
    }

    /// The name of each add-on the build carries, by its id (ADR 0101).
    static var addOnNames: [String: String] { state.addOnNames }

    /// Finds the add-ons' names and reads the templates.
    static func refresh() async {
        let host = AppServices.moduleHost
        let modules = (try? await host.availableModules()) ?? []
        let names = Dictionary(
            modules.map { ($0.id, NameReviewText.name(of: $0)) },
            uniquingKeysWith: { first, _ in first })
        state.found(addOnNames: names)
        followTemplates()
        await templates.load()
        // A folder given a copy of its template's pattern follows it (ADR 0198).
        await AppServices.folderSettings.dropCopies(of: templates.templates)
        AppServices.folderPatterns.lookAgain()
    }

    /// Keeps the marks and the folders' own patterns right as templates change: a deleted
    /// one leaves its patterns to the folders that follow it (ADR 0198).
    private static func followTemplates() {
        templates.onChange = { AppServices.folderPatterns.lookAgain() }
        templates.willDelete = { template in
            let settings = AppServices.folderSettings
            for (root, kept) in await settings.allSettings()
            where kept.madeFrom.contains(template.id) {
                await settings.keepPatterns(
                    below: FileItem.ID(root), of: template,
                    isThere: { FileManager.default.fileExists(atPath: $0.rawValue) })
            }
        }
        templates.didRestore = { await AppServices.folderSettings.dropCopies(of: [$0]) }
    }

    /// Links of folders of `browser` to templates (ADR 0199).
    static func links(for browser: BrowserState) -> TemplateLinks {
        TemplateLinks(
            fileSystem: browser.fileSystem, settings: AppServices.folderSettings,
            templates: templates.templates)
    }

    /// Shows what follows a template now, as after a folder was linked.
    static func linksChanged() {
        AppServices.folderPatterns.lookAgain()
        NotificationCenter.default.post(name: FolderTemplateSheet.foldersMade, object: nil)
    }

    /// Stop Following: `folder` keeps the patterns it had (ADR 0199).
    static func stop(
        _ folder: FileItem.ID, following template: FolderTemplate, in browser: BrowserState
    ) async {
        await FollowTemplateModel.stop(
            folder, following: template, links: links(for: browser),
            undoManager: SharedUndo.manager)
        linksChanged()
    }

    /// The folders that came from the template `id` at `path` in it, as `PatternQuestionSheet`
    /// names them.
    static func reach(of id: String, at path: [String]) async -> String {
        let found = await AppServices.folderSettings.folders(
            madeFrom: id, at: path, following: templates.templates,
            isThere: { FileManager.default.fileExists(atPath: $0.rawValue) })
        return PatternQuestionSheet.reach(following: found.following, own: found.own)
    }

    /// The tree of `folder`, each folder with its name settings (ADR 0101), for saving it,
    /// copying it or offering it in the bar.
    static func tree(of folder: FileItem, in fileSystem: any FileSystemProviding) async throws
        -> FolderTree
    {
        let store = AppServices.folderSettings
        let templates = await self.store.templates()
        return try await fileSystem.folderTree(of: folder) {
            FolderNameSettings(await store.settings(of: $0.id, following: templates).settings)
        }
    }

    /// Gives the folders made from `tree` the name settings it keeps (ADR 0101).
    static func giveNames(of tree: FolderTree, to made: [[String]: FileItem.ID]) async {
        await AppServices.folderSettings.give(
            namesOf: tree, to: made, catalog: Set(addOnNames.keys))
    }

    /// Add to Template: adds the folders of `offer` that `template` lacks to it, with Undo
    /// (ADR 0102).
    static func addMissing(
        of offer: TemplateBarModel.MissingOffer, to template: FolderTemplate,
        undoManager: UndoManager?
    ) async {
        await templates.addMissing(
            offer.missing, from: offer.recognized, year: offer.year, to: template.id,
            undoManager: undoManager)
    }

    /// The bar's state, for the folders of `browser`'s file system.
    static func bar(for browser: BrowserState) -> TemplateBarModel {
        let fileSystem = browser.fileSystem
        let bar = TemplateBarModel(
            fileSystem: fileSystem, settings: AppServices.folderSettings, templates: store,
            yearBefore: { await recognized($0, in: fileSystem) },
            offersMissingFolders: { AppServices.settings.offersMissingFolders })
        bar.isSpelledCorrectly = isSpelledCorrectly
        return bar
    }

    /// Whether `name` is spelled correctly in one of the user's own languages, from Language
    /// & Region, as macOS checks it (ADR 0139); false when none of them has a dictionary.
    static func isSpelledCorrectly(_ name: String) -> Bool {
        let checker = NSSpellChecker.shared
        let languages = SpellingLanguages.chosen(
            preferred: Locale.preferredLanguages, available: checker.availableLanguages)
        return languages.contains { language in
            checker.checkSpelling(
                of: name, startingAt: 0, language: language, wrap: false,
                inSpellDocumentWithTag: 0, wordCount: nil
            ).location == NSNotFound
        }
    }

    /// The folder at `id` read as a template, with the fields Treewise recognizes, for the
    /// bar and missing folders (ADR 0094, ADR 0102, ADR 0160).
    static func recognized(_ id: FileItem.ID, in fileSystem: any FileSystemProviding) async
        -> FolderTree?
    {
        guard let folder = try? await fileSystem.item(at: id),
            let tree = try? await tree(of: folder, in: fileSystem)
        else { return nil }
        return FolderStructureRecognizer.template(of: tree, yearAbove: YearFolders.year(of: id))
    }
}
