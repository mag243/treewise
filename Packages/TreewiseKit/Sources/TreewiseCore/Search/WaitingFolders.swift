import Foundation

/// Folders a `FolderCatalog` still has to read, in the order it reads them.
struct WaitingFolders {
    /// A folder to read, unless it was read since `dueBefore`.
    struct Entry {
        let folder: FileItem.ID
        let dueBefore: Date
    }

    private var entries: [Entry] = []
    private var next = 0
    var isEmpty: Bool { next == entries.count }

    mutating func add(_ folders: [FileItem.ID], dueBefore: Date) {
        entries += folders.map { Entry(folder: $0, dueBefore: dueBefore) }
    }

    /// Adds what `other` still has to read.
    mutating func add(_ other: WaitingFolders) { entries += other.entries[other.next...] }

    mutating func take() -> Entry? {
        guard next < entries.count else { return nil }
        defer { next += 1 }
        return entries[next]
    }
}
