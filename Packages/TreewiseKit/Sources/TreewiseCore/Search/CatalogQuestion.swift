import Foundation

/// One state of a `FolderCatalog`, for a question to look at while reading goes on.
struct CatalogState: Sendable {
    let known: FolderListings
    let failed: [FileItem.ID: Date]
    let retryBefore: Date
    let isWalking: Bool
    let isFull: Bool

    /// Whether `folder` is still to be read: not known, or too old, and not just tried.
    func isOpen(
        _ folder: FileItem.ID, _ listing: FolderListings.Listing?, dueBefore: Date
    ) -> Bool {
        if let tried = failed[folder], tried > retryBefore { return false }
        guard let readAt = listing?.readAt else { return true }
        return readAt < dueBefore
    }
}

/// A question to a `FolderCatalog`. It keeps what fits of each folder, so that only folders
/// read since are looked at again.
struct CatalogQuestion: Sendable {
    struct Answer {
        var found = SubfolderSearch.Found(isWhole: true)
        /// Whether something may differ from the answer before.
        var isNew = false
        var isLast = true
    }

    private struct Match: Sendable {
        let version: Int
        let items: [FileItem]
    }

    let folder: FileItem.ID
    let includesHidden: Bool
    let most: Int
    let fits: @Sendable (FileItem) -> Bool
    private var matches: [FileItem.ID: Match] = [:]

    init(
        folder: FileItem.ID, includesHidden: Bool, most: Int,
        fits: @escaping @Sendable (FileItem) -> Bool
    ) {
        self.folder = folder
        self.includesHidden = includesHidden
        self.most = most
        self.fits = fits
    }

    /// Everything that fits in `state`, which is the last answer once every folder was read
    /// since `dueBefore`.
    mutating func answer(from state: CatalogState, dueBefore: Date) -> Answer {
        var answer = Answer()
        var current: [FileItem.ID: Match] = [:]
        state.known.visit(from: folder, includesHidden: includesHidden) { folder, listing in
            if state.isOpen(folder, listing, dueBefore: dueBefore) { answer.isLast = false }
            guard let listing else { return true }
            let match: Match
            if let before = matches[folder], before.version == listing.version {
                match = before
            } else {
                match = Match(
                    version: listing.version,
                    items: listing.items.filter { (includesHidden || !$0.isHidden) && fits($0) })
                answer.isNew = true
            }
            current[folder] = match
            answer.found.items += match.items
            return answer.found.items.count <= most
        }
        if current.count != matches.count { answer.isNew = true }
        matches = current
        if answer.found.items.count > most {
            answer.found.items = Array(answer.found.items.prefix(most))
            answer.found.isCutShort = true
            answer.isLast = true
        } else if !answer.isLast, !state.isWalking {
            // What is left is not read, as when the list is full.
            answer.found.isCutShort = state.isFull
            answer.isLast = true
        }
        return answer
    }
}
