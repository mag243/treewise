import Foundation
import TreewiseCore

/// A folder Treewise learns from, by the id that is on it (ADR 0189).
public struct FilingFolder: Hashable, Sendable, Identifiable {
    /// The folder's id, under which what was learned from it is kept.
    public let id: String
    /// Where the folder was when Treewise last met it.
    public let path: String
    /// What of it is read.
    public let source: FilingSource

    /// Creates it.
    public init(id: String, path: String, source: FilingSource) {
        self.id = id
        self.path = path
        self.source = source
    }
}

extension FolderSettingsStore {
    /// The folders Treewise learns from, in the order of their paths.
    public func foldersForFiling() -> [FilingFolder] {
        loadIfNeeded()
        return (records ?? [:]).compactMap { id, record in
            record.settings.filing.map { FilingFolder(id: id, path: record.path, source: $0) }
        }
        .sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending }
    }

    /// Has Treewise learn from the folder at `path` as `source` says, or not at all for nil,
    /// and leaves its other settings as they are.
    public func setFiling(_ source: FilingSource?, forFolderAt path: String) {
        var settings =
            settings(forFolderAt: path) ?? FolderSettings(enabledModules: [], templates: [:])
        guard settings.filing != source else { return }
        settings.filing = source
        save(settings, forFolderAt: path)
    }
}
