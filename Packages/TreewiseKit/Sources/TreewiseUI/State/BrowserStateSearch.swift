import Foundation
import TreewiseCore

/// Searching: in the folder a tab shows, and in the folders below it (ADR 0202).
extension BrowserState {
    /// Sets the search text of a tab.
    public func setQuery(_ query: String, in tab: TabModel.ID) {
        var search = content(of: tab).search
        search.text = query
        setSearch(search, in: tab)
    }

    /// Sets what a tab searches for. A search that starts looks in the subfolders when the
    /// last choice says so.
    public func setSearch(_ search: SearchCriteria, in tab: TabModel.ID) {
        var content = content(of: tab)
        guard content.search != search else { return }
        if !content.search.isActive { content.includesSubfolders = settings.searchesSubfolders }
        content.search = search
        contents[tab] = content
        searchSubfolders(in: tab)
    }

    /// Takes away the text and every filter.
    public func clearSearch(in tab: TabModel.ID) {
        setSearch(SearchCriteria(), in: tab)
    }

    /// Whether a tab's search looks in the subfolders too, or its next one will.
    public func searchesSubfolders(in tab: TabModel.ID) -> Bool {
        let content = content(of: tab)
        return content.search.isActive ? content.includesSubfolders : settings.searchesSubfolders
    }

    /// Chooses whether a tab's search looks in the subfolders too, and every search that
    /// starts after it.
    public func setSearchesSubfolders(_ includes: Bool, in tab: TabModel.ID) {
        settings.searchesSubfolders = includes
        contents[tab, default: TabContent()].includesSubfolders = includes
        searchSubfolders(in: tab)
    }

    /// Stops looking and keeps what was found.
    public func stopSearch(in tab: TabModel.ID) {
        searches.removeValue(forKey: tab)?.cancel()
        contents[tab]?.isSearching = false
    }

    /// Searches again when the setting to show hidden files is another than it searched with.
    public func followHiddenFiles(in tab: TabModel.ID) {
        let content = content(of: tab)
        guard content.showsResults, content.searchedHidden != settings.showsHiddenFiles
        else { return }
        searchSubfolders(in: tab)
    }

    /// Shows an item in its own folder, selected; Back returns to the search.
    public func showInFolder(_ item: FileItem, pane: Int) async {
        guard let folder = item.parentID, layout.panes.indices.contains(pane) else { return }
        let tab = layout.panes[pane].activeTabID
        if layout.panes[pane].activeTab.folder == folder {
            clearSearch(in: tab)
        } else {
            await navigate(pane: pane, to: folder)
        }
        await selectOnceShown([item.id], in: tab)
    }

    /// How a pane's list is sorted: by folder only while it shows results.
    public func shownSort(of tab: TabModel.ID, pane: Int) -> ItemSort {
        let sort = sort(of: pane)
        return sort.column == .folder && !content(of: tab).showsResults ? ItemSort() : sort
    }

    /// Looks through the folders below the one a tab shows, when its search asks that, and
    /// ends the looking under way. What was found before and still fits shows until then.
    func searchSubfolders(in tab: TabModel.ID) {
        searches.removeValue(forKey: tab)?.cancel()
        var content = content(of: tab)
        guard content.showsResults, let folder = layout.tab(tab)?.folder else {
            guard content.isSearching || !content.results.isEmpty else { return }
            content.results = []
            content.isSearching = false
            contents[tab] = content
            return
        }
        let matcher = SearchMatcher(content.search, now: .now, calendar: .current)
        content.results = content.results.filter(matcher.matches)
        content.isSearching = true
        content.isCutShort = false
        content.searchedHidden = settings.showsHiddenFiles
        contents[tab] = content
        let results = results(below: folder, matching: matcher)
        searches[tab] = Task { [weak self] in
            var found: [FileItem] = []
            var isCutShort = false
            for await more in results {
                // Another search, or another folder, has taken this one's place.
                guard !Task.isCancelled else { return }
                found = more.isWhole ? more.items : found + more.items
                isCutShort = more.isCutShort
                self?.show(found: found, in: tab)
            }
            guard !Task.isCancelled else { return }
            self?.endSearch(in: tab, found: found, isCutShort: isCutShort)
        }
    }

    /// Answers from the list of the folder's location where it has one (ADR 0218), else by
    /// walking through the folders.
    private func results(
        below folder: FileItem.ID, matching matcher: SearchMatcher
    ) -> AsyncStream<SubfolderSearch.Found> {
        let includesHidden = settings.showsHiddenFiles
        if let catalog = catalogs?.holding(folder) {
            return catalog.results(
                below: folder, includesHidden: includesHidden, fits: matcher.matches)
        }
        return SubfolderSearch(fileSystem: fileSystem).results(
            below: folder, matching: matcher, includesHidden: includesHidden)
    }

    /// Shows what was found so far, before what an earlier look found.
    private func show(found: [FileItem], in tab: TabModel.ID) {
        let ids = Set(found.map(\.id))
        let before = content(of: tab).results.filter { !ids.contains($0.id) }
        contents[tab]?.results = found + before
    }

    private func endSearch(in tab: TabModel.ID, found: [FileItem], isCutShort: Bool) {
        searches[tab] = nil
        contents[tab]?.results = found
        contents[tab]?.isSearching = false
        contents[tab]?.isCutShort = isCutShort
        contents[tab]?.selection.formIntersection(found.map(\.id))
    }

    /// Takes items that were moved away or trashed out of every tab's results at once; the
    /// search that follows would show them until it ends.
    func removeResults(_ ids: Set<FileItem.ID>) {
        for tab in contents.keys where contents[tab]?.results.isEmpty == false {
            contents[tab]?.results.removeAll { ids.contains($0.id) }
        }
    }

    /// Puts a renamed item in its old one's place in every tab's results.
    func replaceResult(_ old: FileItem.ID, with item: FileItem) {
        for tab in contents.keys {
            guard let index = contents[tab]?.results.firstIndex(where: { $0.id == old })
            else { continue }
            contents[tab]?.results.removeAll { $0.id == item.id && $0.id != old }
            guard contents[tab]?.results.indices.contains(index) == true else { continue }
            contents[tab]?.results[index] = item
        }
    }

    // MARK: - Back to a search

    /// Keeps a tab's search and its results for when Back or Forward returns to `folder`.
    func rememberSearch(of tab: TabModel.ID, in folder: FileItem.ID) {
        let content = content(of: tab)
        leftSearches[tab, default: [:]][folder] = content.search.isActive ? content : nil
    }

    /// Whether Back returns to a search that a pane's active tab left for the folder shown.
    public func backReturnsToSearch(pane: Int) -> Bool {
        guard layout.panes.indices.contains(pane) else { return false }
        let tab = layout.panes[pane].activeTab
        return tab.history.backStack.last.map { leftSearches[tab.id]?[$0] != nil } ?? false
    }

    /// Takes back the search left in the folder a tab returned to, if there was one.
    func takeLeftSearch(of tab: TabModel.ID) -> TabContent? {
        guard let folder = layout.tab(tab)?.folder else { return nil }
        return leftSearches[tab]?.removeValue(forKey: folder)
    }

    /// Ends the searches of tabs that are gone.
    func endSearchesOfClosedTabs() {
        for tab in searches.keys where layout.tab(tab) == nil {
            searches.removeValue(forKey: tab)?.cancel()
        }
        for tab in leftSearches.keys where layout.tab(tab) == nil { leftSearches[tab] = nil }
    }
}
