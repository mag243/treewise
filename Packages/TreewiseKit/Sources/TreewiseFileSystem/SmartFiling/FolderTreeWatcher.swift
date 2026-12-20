#if os(macOS)
    import Foundation
    import TreewiseCore

    /// Reports changes anywhere below folders, for the folders Treewise learns from and those
    /// it watches, with or without a window that shows them (ADR 0185).
    public struct FolderTreeWatcher: FolderTreeWatching {
        /// Creates a watcher.
        public init() {}

        public func changes(below folder: FileItem.ID) -> AsyncStream<Void> {
            // What changed is found by reading the folder, so one report waiting is enough.
            AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
                guard let tree = FileEvents.realPath(folder.rawValue),
                    let stop = FileEvents.watch(
                        trees: [tree], accepts: { _ in true },
                        onChange: { _ in continuation.yield() })
                else {
                    continuation.finish()
                    return
                }
                continuation.onTermination = { _ in stop() }
            }
        }
    }
#endif
