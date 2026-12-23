import Foundation
import Observation
import TreewiseCore

/// A changed pattern of a folder that came from no template, offered to the same folder in
/// the other years (ADR 0198).
@MainActor
@Observable
public final class PatternElsewhereModel {
    /// The same folder in another year.
    public struct YearPlace: Identifiable, Hashable, Sendable {
        /// The folder.
        public let id: FileItem.ID
        /// Its year.
        public let label: String
        /// The pattern it has now.
        public let pattern: String?
    }

    /// The folder that gets the pattern.
    public let folder: FileItem
    /// Its name settings, which the years checked get too.
    public let names: FolderNameSettings
    /// The other years' folders that have another pattern, or none, by year.
    public let years: [YearPlace]
    /// The folders that get the pattern.
    public var checked: Set<FileItem.ID>
    @ObservationIgnored private let undo = SettingsUndo()

    private init(folder: FileItem, names: FolderNameSettings, years: [YearPlace]) {
        self.folder = folder
        self.names = names
        self.years = years
        checked = Set(years.filter { $0.pattern == nil }.map(\.id))
    }

    /// The offer for `folder`, which is about to keep `names`; nil when it has no pattern or
    /// no other year lacks it.
    static func make(
        for folder: FileItem, names: FolderNameSettings, in fileSystem: any FileSystemProviding,
        templates: [FolderTemplate], settings: any FolderSettingsStoring
    ) async -> PatternElsewhereModel? {
        guard let pattern = names.pattern,
            let (own, path) = YearFolders.placeOrYear(of: folder.id),
            let years = await RenameInAllYearsModel.years(beside: own, in: fileSystem)
        else { return nil }
        var found: [YearPlace] = []
        for year in years where year != own {
            guard
                let there = await RenameInAllYearsModel.folder(
                    at: path, in: year, fileSystem: fileSystem)
            else { continue }
            let kept = await settings.settings(of: there, following: templates).settings
            guard kept?.keptPattern != pattern else { continue }
            found.append(
                YearPlace(
                    id: there, label: YearFolders.ownYear(of: year).map(String.init) ?? "",
                    pattern: kept?.keptPattern))
        }
        return found.isEmpty
            ? nil : PatternElsewhereModel(folder: folder, names: names, years: found)
    }

    /// Gives the pattern to the years checked, with one Undo. No file is renamed.
    public func save(settings: any FolderSettingsStoring, undoManager: UndoManager?) async {
        let folders = years.map(\.id).filter(checked.contains)
        guard !folders.isEmpty else { return }
        var before: [FileItem.ID: FolderSettings] = [:]
        for folder in folders {
            before[folder] = await settings.settings(forFolderAt: folder.rawValue)
        }
        let (names, had) = (names, before)
        let step = UndoAlongside(
            undo: { await Self.change(folders, settings: settings) { $0.takeBack(had[$1]) } },
            redo: {
                await Self.change(folders, settings: settings) { kept, _ in kept.take(names) }
            })
        await step.redo()
        undo.register(
            step, named: String(localized: "Save Pattern", bundle: .module), undoManager)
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

    /// Waits until an Undo or Redo under way has changed what is kept.
    public func waitForUndo() async { await undo.wait() }
}
