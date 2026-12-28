import Foundation
import Observation
import TreewiseCore
import TreewiseModuleInterface
import TreewiseUI
import UIKit

/// Told each time folders made, or a change of a template or of a folder's link to one, can
/// change what the template bar offers in any window (ADR 0211).
@MainActor
@Observable
final class TemplateFoldersChanged {
    private(set) var count = 0

    func tell() { count += 1 }
}

/// What the template bar and the sheets of templates share with the Mac's (ADR 0211).
extension NameServices {
    static let templateFoldersChanged = TemplateFoldersChanged()

    /// The bar's state, for `browser`'s folders; it also remembers the templates a folder was
    /// made from (ADR 0141).
    static func templateBar(for browser: BrowserState) -> TemplateBarModel {
        let fileSystem = browser.fileSystem
        let settings = browser.settings
        let bar = TemplateBarModel(
            fileSystem: fileSystem, settings: folderSettings, templates: templates,
            yearBefore: { await recognized($0, in: fileSystem) },
            offersMissingFolders: { settings.offersMissingFolders })
        bar.isSpelledCorrectly = isSpelledCorrectly
        return bar
    }

    /// Links of `browser`'s folders to templates (ADR 0199).
    static func links(for browser: BrowserState) -> TemplateLinks {
        TemplateLinks(
            fileSystem: browser.fileSystem, settings: folderSettings,
            templates: templateList.templates)
    }

    /// The tree of `folder`, each folder with its name settings (ADR 0101).
    static func tree(of folder: FileItem, in fileSystem: any FileSystemProviding) async throws
        -> FolderTree
    {
        let store = folderSettings
        let templates = await templates.templates()
        return try await fileSystem.folderTree(of: folder) {
            FolderNameSettings(await store.settings(of: $0.id, following: templates).settings)
        }
    }

    /// The folder at `id` read as a template, with the fields Treewise recognizes
    /// (ADR 0094, ADR 0102, ADR 0160).
    static func recognized(_ id: FileItem.ID, in fileSystem: any FileSystemProviding) async
        -> FolderTree?
    {
        guard let folder = try? await fileSystem.item(at: id),
            let tree = try? await tree(of: folder, in: fileSystem)
        else { return nil }
        return FolderStructureRecognizer.template(of: tree, yearAbove: YearFolders.year(of: id))
    }

    /// Gives the folders made from `tree` the name settings it keeps, of the add-on this app
    /// has (ADR 0101); those that follow a template keep no copy of its patterns (ADR 0198).
    static func giveNames(of tree: FolderTree, to made: [[String]: FileItem.ID]) async {
        await folderSettings.give(
            namesOf: tree, to: made, catalog: [AddOnDescription.defaultModuleID])
    }

    /// Whether `name` is spelled correctly in one of the user's own languages, as iOS checks
    /// it (ADR 0139); false when none of them has a dictionary.
    private static func isSpelledCorrectly(_ name: String) -> Bool {
        let checker = UITextChecker()
        let languages = SpellingLanguages.chosen(
            preferred: Locale.preferredLanguages, available: UITextChecker.availableLanguages)
        return languages.contains { language in
            checker.rangeOfMisspelledWord(
                in: name, range: NSRange(name.startIndex..., in: name), startingAt: 0,
                wrap: false, language: language
            ).location == NSNotFound
        }
    }
}
