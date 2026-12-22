import Foundation
import TreewiseCore

/// A folder Treewise learns from, by the id that is on it (ADR 0189).
public struct SmartFilingFolder: Hashable, Sendable, Identifiable {
    /// The folder's id, under which what was learned from it is kept.
    public let id: String
    /// Where the folder was when Treewise last met it.
    public let path: String
    /// What of it is read.
    public let source: SmartFilingSource

    /// Creates it.
    public init(id: String, path: String, source: SmartFilingSource) {
        self.id = id
        self.path = path
        self.source = source
    }
}

extension FolderSettingsStore {
    /// The folders Treewise learns from, in the order of their paths.
    public func foldersForSmartFiling() -> [SmartFilingFolder] {
        loadIfNeeded()
        return (records ?? [:]).compactMap { id, record in
            record.settings.smartFiling.map {
                SmartFilingFolder(id: id, path: record.path, source: $0)
            }
        }
        .sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending }
    }

    /// Has Treewise learn from the folder at `path` as `source` says, or not at all for nil,
    /// and leaves its other settings as they are.
    public func setSmartFiling(_ source: SmartFilingSource?, forFolderAt path: String) {
        var settings =
            settings(forFolderAt: path) ?? FolderSettings(enabledModules: [], templates: [:])
        guard settings.smartFiling != source else { return }
        settings.smartFiling = source
        save(settings, forFolderAt: path)
    }
}
