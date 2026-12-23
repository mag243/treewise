import Foundation
import Observation
import TreewiseCore

/// A pattern just kept in a folder, offered to the templates the folder came from and to
/// the same folder in the other years, as the sheet after Suggest Names shows it (ADR 0198).
@MainActor
@Observable
public final class PatternElsewhereModel {
    /// A folder of a template to give the pattern to.
    public struct TemplatePlace: Identifiable, Hashable, Sendable {
        /// The template.
        public let template: FolderTemplate
        /// The folder's path in it, as `FolderTree.folder(at:)` takes it.
        public let path: [String]
        /// The pattern the template has for it now.
        public let pattern: String?

        public var id: String { "template/\(template.id)" }
    }

    /// The same folder in another year.
    public struct YearPlace: Identifiable, Hashable, Sendable {
        /// The folder.
        public let folder: FileItem.ID
        /// Its year, as the sheet shows it.
        public let label: String
        /// The pattern it keeps now.
        public let pattern: String?

        public var id: String { "folder/\(folder.rawValue)" }
    }

    /// The folder that keeps the pattern.
    public let folder: FileItem
    /// Its name settings, which the places checked get.
    public let names: FolderNameSettings
    /// The templates that have another pattern for the folder, or none.
    public let templates: [TemplatePlace]
    /// The other years' folders that have another pattern, or none, by year.
    public let years: [YearPlace]
    /// The ids of the places that get the pattern.
    public var checked: Set<String>
    private var changing: Task<Void, Never>?

    private init(
        folder: FileItem, names: FolderNameSettings, templates: [TemplatePlace],
        years: [YearPlace], checked: Set<String>
    ) {
        self.folder = folder
        self.names = names
        self.templates = templates
        self.years = years
        self.checked = checked
    }

    /// The offer for `folder`, which just kept `names`; nil when there is nothing to ask:
    /// it has no pattern, or its template's, or every other place has the pattern already.
    public static func make(
        for folder: FileItem, names: FolderNameSettings, in fileSystem: any FileSystemProviding,
        templates: [FolderTemplate], settings: any FolderSettingsStoring
    ) async -> PatternElsewhereModel? {
        guard let pattern = names.pattern else { return nil }
        let origin = await TemplateOfFolder.find(folder.id, among: templates, settings: settings)
        let inTemplates = origin.places.map {
            TemplatePlace(template: $0.template, path: $0.path, pattern: $0.names?.pattern)
        }
        if !origin.isOneOfSeveralGuessed, inTemplates.contains(where: { $0.pattern == pattern }) {
            return nil
        }
        let years = await years(of: folder.id, in: fileSystem, settings: settings)
            .filter { $0.pattern != pattern }
        let others = inTemplates.filter { $0.pattern != pattern }
        guard !(years.isEmpty && others.isEmpty) else { return nil }
        let checked =
            (origin.isOneOfSeveralGuessed ? [] : others.map(\.id))
            + years.filter { $0.pattern == nil }.map(\.id)
        return PatternElsewhereModel(
            folder: folder, names: names, templates: others, years: years, checked: Set(checked))
    }

    private static func years(
        of folder: FileItem.ID, in fileSystem: any FileSystemProviding,
        settings: any FolderSettingsStoring
    ) async -> [YearPlace] {
        guard let (own, path) = YearFolders.placeOrYear(of: folder),
            let years = await RenameInAllYearsModel.years(beside: own, in: fileSystem)
        else { return [] }
        var found: [YearPlace] = []
        for year in years where year != own {
            guard
                let there = await RenameInAllYearsModel.folder(
                    at: path, in: year, fileSystem: fileSystem)
            else { continue }
            found.append(
                YearPlace(
                    folder: there, label: YearFolders.ownYear(of: year).map(String.init) ?? "",
                    pattern: await settings.settings(forFolderAt: there.rawValue)?.keptPattern))
        }
        return found
    }

    // MARK: Giving the pattern

    /// Use Pattern: gives the pattern to the places checked, with one Undo.
    public func use(
        templates model: FolderTemplatesModel, settings: any FolderSettingsStoring,
        undoManager: UndoManager?
    ) async {
        let places = templates.filter { checked.contains($0.id) }
        let folders = years.filter { checked.contains($0.id) }.map(\.folder)
        guard !(places.isEmpty && folders.isEmpty) else { return }
        await model.load()
        // As they are now: a template may have changed since the sheet opened.
        let originals = places.compactMap { place in
            model.templates.first { $0.id == place.template.id }
        }
        let changed = originals.map { original in
            var template = original
            for place in places where place.template.id == original.id {
                template.root = template.root.settingNames(names, at: place.path)
            }
            return template
        }
        var before: [FileItem.ID: FolderSettings] = [:]
        for folder in folders {
            before[folder] = await settings.settings(forFolderAt: folder.rawValue)
        }
        let (names, had) = (names, before)
        let step = UndoAlongside(
            undo: {
                await model.replace(originals)
                await Self.change(folders, settings: settings) { $0.takeBack(had[$1]) }
            },
            redo: {
                await model.replace(changed)
                await Self.change(folders, settings: settings) { kept, _ in kept.take(names) }
            })
        await step.redo()
        register(step, undoManager)
    }

    private static func change(
        _ folders: [FileItem.ID], settings: any FolderSettingsStoring,
        by change: (inout FolderSettings, FileItem.ID) -> Void
    ) async {
        for folder in folders {
            var kept =
                await settings.settings(forFolderAt: folder.rawValue)
                ?? FolderSettings(enabledModules: [], templates: [:])
            change(&kept, folder)
            await settings.save(kept, forFolderAt: folder.rawValue)
        }
    }

    private func register(_ step: UndoAlongside, _ undoManager: UndoManager?) {
        guard let undoManager else { return }
        undoManager.registerUndo(withTarget: self) { model in
            let earlier = model.changing
            model.changing = Task {
                await earlier?.value
                await step.undo()
            }
            model.register(step.reversed, undoManager)
        }
        undoManager.setActionName(String(localized: "Use Pattern", bundle: .module))
    }

    /// Waits until an Undo or Redo under way has changed what is kept.
    public func waitForUndo() async { await changing?.value }
}
