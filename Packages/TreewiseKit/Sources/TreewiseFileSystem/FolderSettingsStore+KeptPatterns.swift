import Foundation
import TreewiseCore

/// A folder's pattern, as its icon's mark and the details pane show it.
public struct KeptPattern: Hashable, Sendable {
    /// The pattern.
    public let text: String
    /// The template it comes from; nil for a pattern of the folder's own (ADR 0198).
    public let templateName: String?

    /// A pattern, from the template named `templateName` or the folder's own.
    public init(text: String, templateName: String?) {
        self.text = text
        self.templateName = templateName
    }
}

/// What a folder's icon and the details pane show of what is kept for it.
public struct KeptOfFolder: Hashable, Sendable {
    /// Its pattern.
    public let pattern: KeptPattern?
    /// The name of the template the folder itself is linked to, the one used last
    /// (ADR 0206); nil for the folders in it.
    public let followedTemplate: String?
}

/// The patterns kept for folders, to mark their icons with (ADR 0195).
extension FolderSettingsStore {
    /// The pattern of each folder at `paths` that has one, by its path.
    public nonisolated func keptPatterns(
        ofFoldersAt paths: [String], following templates: [FolderTemplate] = []
    ) async -> [String: KeptPattern] {
        await kept(ofFoldersAt: paths, following: templates).compactMapValues(\.pattern)
    }

    /// What is kept for each folder at `paths` that has a pattern, its own or that of the
    /// template it follows among `templates` (ADR 0198), or is linked to one. Only the ids on
    /// the folders are read, away from the store, and nothing is changed: a folder that moved
    /// or was copied is found by its id, and its settings are brought up to date when they
    /// are asked for.
    public nonisolated func kept(
        ofFoldersAt paths: [String], following templates: [FolderTemplate] = []
    ) async -> [String: KeptOfFolder] {
        guard !paths.isEmpty, await keepsAny(following: templates) else { return [:] }
        // The folders above are shared by those in one folder, so each id is read once.
        let above =
            templates.isEmpty
            ? [] : Set(paths.flatMap { FollowedTemplate.foldersAbove(FileItem.ID($0)) })
        let all = Set(paths).union(above.map(\.rawValue))
        let ids = all.map { (path: $0, id: Self.id(onFolderAt: $0)) }
        return await kept(of: ids, at: paths, following: templates)
    }

    /// An element each time settings may have changed, for whoever shows them; several
    /// changes in a row may come as one.
    public func saves() -> AsyncStream<Void> {
        let (stream, continuation) = AsyncStream.makeStream(
            of: Void.self, bufferingPolicy: .bufferingNewest(1))
        let id = UUID()
        saveListeners[id] = continuation
        continuation.onTermination = { [weak self] _ in
            Task { await self?.stopTelling(id) }
        }
        return stream
    }

    private func stopTelling(_ id: UUID) { saveListeners[id] = nil }

    /// Whether any folder has a pattern of its own, or came from a template.
    private func keepsAny(following templates: [FolderTemplate]) -> Bool {
        loadIfNeeded()
        return records?.values.contains {
            $0.settings.keptPattern != nil
                || (!templates.isEmpty && !$0.settings.madeFrom.isEmpty)
        } ?? false
    }

    private func kept(
        of folders: [(path: String, id: String?)], at paths: [String],
        following templates: [FolderTemplate]
    ) -> [String: KeptOfFolder] {
        let byPath = Dictionary(
            (records ?? [:]).values.filter { !$0.isOnFolder }.map { ($0.path, $0.settings) },
            uniquingKeysWith: { first, _ in first })
        var settings: [String: FolderSettings] = [:]
        for folder in folders {
            settings[folder.path] =
                folder.id.flatMap { records?[$0]?.settings } ?? byPath[folder.path]
        }
        var kept: [String: KeptOfFolder] = [:]
        for path in paths {
            let pattern = Self.pattern(ofFolderAt: path, settings, following: templates)
            let linked = settings[path]?.madeFrom.reversed().lazy
                .compactMap { id in templates.first { $0.id == id }?.name }.first
            guard pattern != nil || linked != nil else { continue }
            kept[path] = KeptOfFolder(pattern: pattern, followedTemplate: linked)
        }
        return kept
    }

    private static func pattern(
        ofFolderAt path: String, _ settings: [String: FolderSettings],
        following templates: [FolderTemplate]
    ) -> KeptPattern? {
        let own = settings[path] ?? FolderSettings(enabledModules: [], templates: [:])
        let template = FollowedTemplate.find(
            FileItem.ID(path), among: templates,
            madeFrom: { settings[$0.rawValue]?.madeFrom ?? [] })
        if let template, let names = template.names, own.follows(names) {
            return names.pattern.map {
                KeptPattern(text: $0, templateName: template.template.name)
            }
        }
        return own.keptPattern.map { KeptPattern(text: $0, templateName: nil) }
    }
}
