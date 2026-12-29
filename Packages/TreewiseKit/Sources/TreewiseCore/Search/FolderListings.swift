import Foundation

/// What is known of the folders of one location (ADR 0218): the items of each and when they
/// were read. A value, so a question looks at one state of it while reading goes on.
struct FolderListings: Sendable {
    /// What is known of one folder.
    struct Listing: Sendable {
        var items: [FileItem]
        /// When it was read; nil once something in it is known to have changed since.
        var readAt: Date?
        /// Another number after every change, never used before.
        var version: Int
    }

    private(set) var listings: [FileItem.ID: Listing] = [:]
    /// How many items all folders hold together.
    private(set) var count = 0
    /// The folder each known folder is in.
    private(set) var parents: [FileItem.ID: FileItem.ID] = [:]
    private var nextVersion = 0

    subscript(folder: FileItem.ID) -> Listing? { listings[folder] }

    /// Whether the walk goes into `item`: another volume is not part of the location.
    static func goesInto(_ item: FileItem, includesHidden: Bool) -> Bool {
        item.isContainer && item.kind != .volume && (includesHidden || !item.isHidden)
    }

    /// Takes what was read of `folder`. Folders that are not in it go from the list, with all below them.
    mutating func set(_ items: [FileItem], of folder: FileItem.ID, at date: Date?) {
        let sorted = items.sorted { $0.id.rawValue < $1.id.rawValue }
        let present = Set(items.map(\.id))
        let gone = (listings[folder]?.items ?? []).filter {
            $0.isContainer && !present.contains($0.id)
        }
        for item in gone { forget(item.id) }
        for item in sorted where item.isContainer { parents[item.id] = folder }
        count += sorted.count - (listings[folder]?.items.count ?? 0)
        listings[folder] = Listing(items: sorted, readAt: date, version: newVersion())
    }

    /// Notes that something in `folder` changed, so it is read again; what is known stays.
    mutating func markChanged(_ folder: FileItem.ID) {
        guard var listing = listings[folder] else { return }
        listing.readAt = nil
        listing.version = newVersion()
        listings[folder] = listing
    }

    /// The folders known, to keep them.
    var folders: [CatalogRecord.Folder] {
        listings.map {
            CatalogRecord.Folder(id: $0.key, readAt: $0.value.readAt, items: $0.value.items)
        }
    }

    /// Takes folders kept earlier, but for those known by now.
    mutating func adopt(_ folders: [CatalogRecord.Folder]) {
        for folder in folders where listings[folder.id] == nil {
            set(folder.items, of: folder.id, at: folder.readAt)
        }
    }

    /// Visits `start` and every folder known below it, the nearest first, until `visit`
    /// gives false.
    func visit(
        from start: FileItem.ID, includesHidden: Bool, _ visit: (FileItem.ID, Listing?) -> Bool
    ) {
        var level = [start]
        while !level.isEmpty {
            var below: [FileItem.ID] = []
            for folder in level {
                let listing = listings[folder]
                guard visit(folder, listing) else { return }
                for item in listing?.items ?? []
                where Self.goesInto(item, includesHidden: includesHidden) {
                    below.append(item.id)
                }
            }
            level = below
        }
    }

    private mutating func forget(_ folder: FileItem.ID) {
        var gone = [folder]
        while let next = gone.popLast() {
            parents[next] = nil
            guard let listing = listings.removeValue(forKey: next) else { continue }
            count -= listing.items.count
            gone += listing.items.filter(\.isContainer).map(\.id)
        }
    }

    private mutating func newVersion() -> Int {
        nextVersion += 1
        return nextVersion
    }
}
