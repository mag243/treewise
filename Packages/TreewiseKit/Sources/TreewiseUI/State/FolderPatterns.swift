import Foundation
import Observation
import TreewiseCore
import TreewiseFileSystem

/// The patterns kept for the folders on screen, in every window, to mark their icons with
/// (ADR 0195). They are stored with the folders' settings, so no folder is read for them.
@MainActor
@Observable
public final class FolderPatterns {
    /// The pattern of each folder looked at that has one.
    public var patterns: [FileItem.ID: String] { shown.mapValues(\.text) }
    /// The same, with the template a pattern comes from (ADR 0198).
    public private(set) var shown: [FileItem.ID: KeptPattern] = [:]

    @ObservationIgnored private let store: FolderSettingsStore
    /// The templates whose patterns folders follow.
    @ObservationIgnored private let templates: @MainActor () -> [FolderTemplate]
    @ObservationIgnored private var lookedAt: Set<FileItem.ID> = []
    @ObservationIgnored private var waiting: Set<FileItem.ID> = []
    @ObservationIgnored private var looking: Task<Void, Never>?
    @ObservationIgnored private var following: Task<Void, Never>?

    /// Creates the patterns of `store`, followed from now on, of folders that follow
    /// `templates` too; a change of those is told with `lookAgain()`.
    public init(
        store: FolderSettingsStore,
        templates: @escaping @MainActor () -> [FolderTemplate] = { [] }
    ) {
        self.store = store
        self.templates = templates
        following = Task { [weak self] in
            let saves = await store.saves()
            // What was kept before anyone was told is looked at again.
            if let self { look(at: lookedAt) }
            for await _ in saves {
                guard let self else { return }
                look(at: lookedAt)
            }
        }
    }

    deinit { following?.cancel() }

    /// Looks whether the folders have a pattern; `patterns` follows soon after.
    public func look(at folders: some Sequence<FileItem.ID>) {
        waiting.formUnion(folders)
        guard !waiting.isEmpty, looking == nil else { return }
        looking = Task { [weak self] in
            while let self, await lookAtThoseWaiting() {}
        }
    }

    /// Looks again at every folder looked at, as after a template changed.
    public func lookAgain() { look(at: lookedAt) }

    /// Waits until every folder asked about was looked at.
    func settle() async { await looking?.value }

    /// Looks at the folders that wait; false when there are none.
    private func lookAtThoseWaiting() async -> Bool {
        guard !waiting.isEmpty else {
            looking = nil
            return false
        }
        let folders = waiting
        waiting = []
        lookedAt.formUnion(folders)
        let kept = await store.keptPatterns(
            ofFoldersAt: folders.map(\.rawValue), following: templates())
        var found = shown
        for folder in folders { found[folder] = kept[folder.rawValue] }
        if found != shown { shown = found }
        return true
    }
}
