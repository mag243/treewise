import Synchronization
import TreewiseCore

/// Changes below folders that a test reports itself, instead of the disk.
public final class ScriptedTreeChanges: FolderTreeWatching {
    private let listeners = Mutex<[FileItem.ID: [AsyncStream<Void>.Continuation]]>([:])

    /// Creates it with nothing followed.
    public init() {}

    public func changes(below folder: FileItem.ID) -> AsyncStream<Void> {
        AsyncStream { continuation in
            listeners.withLock { $0[folder, default: []].append(continuation) }
        }
    }

    /// Ends following `path`, as for a folder that is not there.
    public func end(below path: String) {
        let ended = listeners.withLock { $0.removeValue(forKey: FileItem.ID(path)) } ?? []
        for listener in ended { listener.finish() }
    }

    /// Tells those that follow `path` that something changed below it.
    public func report(below path: String) {
        for listener in listeners.withLock({ $0[FileItem.ID(path)] ?? [] }) { listener.yield() }
    }
}
