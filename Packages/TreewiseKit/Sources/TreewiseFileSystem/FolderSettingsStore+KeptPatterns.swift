import Foundation
import TreewiseCore

/// The patterns kept for folders, to mark their icons with (ADR 0195).
extension FolderSettingsStore {
    /// The kept pattern of each folder at `paths` that has one, by its path. Only the ids on
    /// the folders are read, away from the store, and nothing is changed: a folder that moved
    /// or was copied is found by its id, and its settings are brought up to date when they
    /// are asked for.
    public nonisolated func keptPatterns(ofFoldersAt paths: [String]) async -> [String: String] {
        guard !paths.isEmpty, await keepsAnyPattern else { return [:] }
        let ids = paths.map { (path: $0, id: Self.id(onFolderAt: $0)) }
        return await keptPatterns(of: ids)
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

    private var keepsAnyPattern: Bool {
        loadIfNeeded()
        return records?.values.contains { $0.settings.keptPattern != nil } ?? false
    }

    private func keptPatterns(of folders: [(path: String, id: String?)]) -> [String: String] {
        let byPath = Dictionary(
            (records ?? [:]).values.filter { !$0.isOnFolder }.map { ($0.path, $0.settings) },
            uniquingKeysWith: { first, _ in first })
        var patterns: [String: String] = [:]
        for folder in folders {
            let settings = folder.id.flatMap { records?[$0]?.settings } ?? byPath[folder.path]
            patterns[folder.path] = settings?.keptPattern
        }
        return patterns
    }
}
