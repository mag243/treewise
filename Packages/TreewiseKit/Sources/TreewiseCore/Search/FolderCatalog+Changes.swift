import Foundation

/// What a `FolderCatalog` is told by whoever read or changed a folder elsewhere (ADR 0218).
enum CatalogNews: Sendable {
    /// The items of a folder, as read to show it.
    case read([FileItem], of: FileItem.ID, at: Date)
    /// What Treewise itself changed.
    case changed(CatalogChange)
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
    /// Takes the items of a folder that was read to show it.
    public func note(_ items: [FileItem], of folder: FileItem.ID) {
        take(.read(items, of: folder, at: now()))
    }

    /// Takes what Treewise changed: what went and came shows at once, and the folders are read
    /// again in this round, or in the next one.
    public func note(_ change: CatalogChange) { take(.changed(change)) }

    /// Notes that the entries of `folder` changed.
    public func markChanged(_ folder: FileItem.ID) { note(CatalogChange(folders: [folder])) }

    /// What comes before the kept list is taken up waits for it, as it is newer.
    private func take(_ news: CatalogNews) {
        hasNews = true
        guard isTakenUp else {
            if case .read(_, let folder, _) = news {
                early.removeAll {
                    if case .read(_, folder, _) = $0 { true } else { false }
                }
            }
            early.append(news)
            return
        }
        learn(news)
        readNext()
        tellListeners()
    }

    /// Puts `news` in the list.
    func learn(_ news: CatalogNews) {
        switch news {
        case .read(let items, let folder, let date):
            known.set(items, of: folder, at: date)
            failed[folder] = nil
            setOutdated(folder)
            if isWalking { wait(for: items, isNear: true, dueBefore: .distantPast) }
        case .changed(let change):
            known.apply(change).forEach(setOutdated)
            for folder in change.folders {
                known.markChanged(folder)
                failed[folder] = nil
                setOutdated(folder)
            }
            if isWalking { near.add(Array(change.folders), dueBefore: .distantPast) }
        }
    }

    /// A reading of `folder` under way began before what is known now.
    private func setOutdated(_ folder: FileItem.ID) { underWay[folder]?.isOutdated = true }
}
