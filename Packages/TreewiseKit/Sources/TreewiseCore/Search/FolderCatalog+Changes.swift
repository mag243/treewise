import Foundation

/// What a `FolderCatalog` is told by whoever read or changed a folder elsewhere (ADR 0218).
enum CatalogNews: Sendable {
    /// The items of a folder, as read to show it, and when that reading began.
    case read([FileItem], of: FileItem.ID, since: Date)
    /// What Treewise itself changed.
    case changed(CatalogChange, at: Date)
}

/// What an operation of Treewise did to the folders of a list.
public struct CatalogChange: Sendable {
    /// The folders whose entries changed.
    public var folders: Set<FileItem.ID>
    /// The items that are not where they were.
    public var gone: Set<FileItem.ID>
    /// The items that came, or took the place of another.
    public var arrived: [FileItem]

    /// Creates a change.
    public init(
        folders: Set<FileItem.ID>, gone: Set<FileItem.ID> = [], arrived: [FileItem] = []
    ) {
        self.folders = folders
        self.gone = gone
        self.arrived = arrived
    }
}

extension FolderCatalog {
    /// Takes the items of a folder that was read to show it. `began` is when that reading
    /// began: what is known to be newer than that stays.
    public func note(_ items: [FileItem], of folder: FileItem.ID, readSince began: Date) {
        take(.read(items, of: folder, since: began))
    }

    /// Takes what Treewise changed: what went and came shows at once, and the folders are read
    /// again in this round, or in the next one.
    public func note(_ change: CatalogChange) { take(.changed(change, at: now())) }

    /// Notes that the entries of `folder` changed.
    public func markChanged(_ folder: FileItem.ID) { note(CatalogChange(folders: [folder])) }

    /// What comes before the kept list is taken up waits for it, as it is newer.
    private func take(_ news: CatalogNews) {
        hasNews = true
        guard isTakenUp else {
            keepEarly(news)
            return
        }
        learn(news)
        readNext()
        tellListeners()
    }

    /// Keeps `news` until then, of each folder only the newest reading, for the memory.
    private func keepEarly(_ news: CatalogNews) {
        if case .read(_, let folder, let began) = news {
            let before = early.firstIndex {
                if case .read(_, folder, _) = $0 { true } else { false }
            }
            if let before, case .read(_, _, let earlier) = early[before] {
                guard earlier <= began else { return }
                early.remove(at: before)
            }
        }
        early.append(news)
    }

    /// Puts `news` in the list.
    func learn(_ news: CatalogNews) {
        switch news {
        case .read(let items, let folder, let began):
            guard !isKnown(folder, after: began) else { return }
            set(items, of: folder, readSince: began)
            setOutdated(folder)
            if isWalking { wait(for: items, isNear: true, dueBefore: .distantPast) }
        case .changed(let change, let date):
            for folder in change.folders.union(known.apply(change)) {
                known.markChanged(folder)
                failed[folder] = nil
                changedAt[folder] = date
                setOutdated(folder)
            }
            if !change.arrived.isEmpty { tryAgainWhatIsNotInTheList() }
            if isWalking { near.add(Array(change.folders), dueBefore: .distantPast) }
        }
    }

    /// Puts the items of `folder` in the list, from a reading that began at `began`.
    func set(_ items: [FileItem], of folder: FileItem.ID, readSince began: Date) {
        known.set(items, of: folder, at: began)
        failed[folder] = nil
        changedAt[folder] = nil
    }

    /// Whether something newer is known of `folder` than a reading that began at `began` gives.
    private func isKnown(_ folder: FileItem.ID, after began: Date) -> Bool {
        [changedAt[folder], known[folder]?.readAt].contains { $0.map { $0 > began } ?? false }
    }

    /// A folder that came may hold folders that were not found while it was away, and those
    /// being looked for now may miss it.
    private func tryAgainWhatIsNotInTheList() {
        for folder in Set(failed.keys).union(underWay.keys)
        where folder != root && known.parents[folder] == nil {
            failed[folder] = nil
            setOutdated(folder)
        }
    }

    /// A reading of `folder` under way began before what is known now.
    private func setOutdated(_ folder: FileItem.ID) { underWay[folder]?.isOutdated = true }
}
