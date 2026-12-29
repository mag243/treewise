import Foundation

/// Reads the folders a full `FolderCatalog` has no room for, for one question, without
/// keeping them (ADR 0218).
struct UnlistedFolders: Sendable {
    let read: FolderCatalog.Reading
    let includesHidden: Bool

    /// Reads `folders` and all below them, `FolderCatalog.width` at a time and the nearest
    /// first, and gives the items of each to `take`, until that gives false. A folder that
    /// cannot be read is passed over.
    func walk(from folders: [FileItem.ID], _ take: ([FileItem]) -> Bool) async {
        await withTaskGroup(of: [FileItem].self) { group in
            var waiting = folders
            var next = 0
            var underWay = 0
            repeat {
                while next < waiting.count, underWay < FolderCatalog.width {
                    let folder = waiting[next]
                    group.addTask { [read] in (try? await read(folder)) ?? [] }
                    next += 1
                    underWay += 1
                }
                guard let items = await group.next() else { return }
                underWay -= 1
                guard !Task.isCancelled, take(items.filter { includesHidden || !$0.isHidden })
                else { return group.cancelAll() }
                waiting += items.filter {
                    FolderListings.goesInto($0, includesHidden: includesHidden)
                }.map(\.id).sorted { $0.rawValue < $1.rawValue }
            } while next < waiting.count || underWay > 0
        }
    }
}
