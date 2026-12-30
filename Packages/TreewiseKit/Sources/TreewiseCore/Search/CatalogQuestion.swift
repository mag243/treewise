import Foundation

/// One state of a `FolderCatalog`, for a question to look at while reading goes on.
struct CatalogState: Sendable {
    let known: FolderListings
    let failed: [FileItem.ID: Date]
    let isWalking: Bool
    let isFull: Bool

    /// Whether `folder` is still to be read: not known, or too old, and not just tried.
    func isOpen(
        _ folder: FileItem.ID, _ listing: FolderListings.Listing?, _ limits: CatalogLimits
    ) -> Bool {
        if let tried = failed[folder], tried > limits.retryBefore { return false }
        guard let readAt = listing?.readAt else { return true }
        return readAt < limits.dueBefore
    }
}

/// From when on what is known is new enough. A question keeps its own, so a folder that
/// cannot be read is tried once for it, however long it lasts.
struct CatalogLimits: Sendable {
    /// What was read before this is read again.
    let dueBefore: Date
    /// What could not be read is tried again when that was before this.
    let retryBefore: Date
}

/// A question to a `FolderCatalog`. It keeps what fits of each folder, so that only folders
/// read since are looked at again.
struct CatalogQuestion: Sendable {
    struct Answer {
        var found = SubfolderSearch.Found(isWhole: true)
        /// Whether what was found may differ from the answer before.
        var isNew = false
        var isLast = true
        /// The nearest folders a full list does not hold, for the question to read itself.
        var unlisted: [FileItem.ID] = []
    }

    private struct Match: Sendable {
        let version: Int
        let items: [FileItem]
    }

    let folder: FileItem.ID
    let includesHidden: Bool
    let most: Int
    let readsUnlisted: Bool
    let fits: @Sendable (FileItem) -> Bool
    private var matches: [FileItem.ID: Match] = [:]

    init(
        folder: FileItem.ID, includesHidden: Bool, most: Int, readsUnlisted: Bool,
        fits: @escaping @Sendable (FileItem) -> Bool
    ) {
        self.folder = folder
        self.includesHidden = includesHidden
        self.most = most
        self.readsUnlisted = readsUnlisted
        self.fits = fits
    }

    /// Everything that fits in `state`, which is the last answer once every folder was read
    /// as `limits` asks.
    mutating func answer(from state: CatalogState, limits: CatalogLimits) -> Answer {
        var answer = Answer()
        var current: [FileItem.ID: Match] = [:]
        state.known.visit(from: folder, includesHidden: includesHidden) { folder, listing in
            if state.isOpen(folder, listing, limits) {
                answer.isLast = false
                if listing == nil { answer.unlisted.append(folder) }
            }
            guard let listing else { return true }
            let match: Match
            let before = matches[folder]
            if let before, before.version == listing.version {
                match = before
            } else {
                match = Match(
                    version: listing.version,
                    items: listing.items.filter { (includesHidden || !$0.isHidden) && fits($0) })
                if match.items != before?.items ?? [] { answer.isNew = true }
            }
            current[folder] = match
            answer.found.items += match.items
            return answer.found.items.count <= most
        }
        // A folder that is gone takes along what fitted in it.
        if matches.contains(where: { current[$0.key] == nil && !$0.value.items.isEmpty }) {
            answer.isNew = true
        }
        matches = current
        if answer.found.items.count > most {
            answer.found.items = Array(answer.found.items.prefix(most))
            answer.found.isCutShort = true
            answer.isLast = true
            answer.unlisted = []
        } else if !answer.isLast, !state.isWalking {
            // What is left is not read, as when the list is full.
            if !state.isFull || !readsUnlisted { answer.unlisted = [] }
            answer.found.isCutShort = state.isFull && answer.unlisted.isEmpty
            answer.isLast = true
        }
        return answer
    }
}
