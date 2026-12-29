import Foundation

/// Reads the folders a full `FolderCatalog` has no room for, for one question, without
/// keeping them (ADR 0218).
struct UnlistedFolders: Sendable {
    let read: FolderCatalog.Reading
    let includesHidden: Bool

    /// Reads `folders` and all below them, `FolderCatalog.width` at a time and the nearest
    /// first, and gives the items of each to `take`, until that gives false. A folder that
    /// cannot be read is passed over. It ends without the folders still being read then, as a
    /// provider that does not answer cannot be stopped.
    func walk(from folders: [FileItem.ID], _ take: ([FileItem]) -> Bool) async {
        let (results, continuation) = AsyncStream<(FileItem.ID, [FileItem])>.makeStream()
        var waiting = folders
        var next = 0
        var underWay: [FileItem.ID: Task<Void, Never>] = [:]
        defer { for reading in underWay.values { reading.cancel() } }
        func readNext() {
            while next < waiting.count, underWay.count < FolderCatalog.width {
                let folder = waiting[next]
                next += 1
                underWay[folder] = Task { [read] in
                    continuation.yield((folder, (try? await read(folder)) ?? []))
                }
            }
        }
        readNext()
        guard !underWay.isEmpty else { return }
        for await (folder, items) in results {
            underWay[folder] = nil
            guard !Task.isCancelled, take(items.filter { includesHidden || !$0.isHidden })
            else { return }
            waiting += items.filter {
                FolderListings.goesInto($0, includesHidden: includesHidden)
            }.map(\.id).sorted { $0.rawValue < $1.rawValue }
            readNext()
            if underWay.isEmpty { return }
        }
    }
}
