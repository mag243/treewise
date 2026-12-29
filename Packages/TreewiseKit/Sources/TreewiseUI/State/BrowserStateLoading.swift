import Foundation
import TreewiseCore

extension BrowserState {
    /// The watch on the folder an active tab shows, and the following of its git state.
    struct Watch {
        let folder: FileItem.ID
        let task: Task<Void, Never>
        var gitFollowing: Task<Void, Never>?

        func cancel() {
            task.cancel()
            gitFollowing?.cancel()
        }
    }

    /// Reads the folder a tab shows. When the folder is gone, the tab moves to
    /// the nearest folder that is left. Only the tab's latest reading shows:
    /// an earlier one that ends later read an older state, such as a large
    /// archive's listing that began before a change to it ended. A search in the subfolders
    /// is done again; for a change the watcher reports, only when the folder's items changed
    /// and none is under way, so a folder that keeps changing does not keep it from ending.
    func load(_ tab: TabModel.ID, isReported: Bool = false) async {
        guard let folder = layout.tab(tab)?.folder else { return }
        let number = (latestLoads[tab] ?? 0) + 1
        latestLoads[tab] = number
        noticeReading(tab, number: number)
        // Watched before it is read, so that a change during the reading is heard.
        updateWatches()
        do {
            let began = Date.now
            let items = try await fileSystem.contents(of: folder)
            await catalogs?.holding(folder)?.note(items, of: folder, readSince: began)
            let folderItem = try? await fileSystem.item(at: folder)
            let ancestry = (try? await fileSystem.ancestorIDs(of: folder)) ?? []
            let capacity = try? await fileSystem.availableCapacity(of: folder)
            guard latestLoads[tab] == number, layout.tab(tab)?.folder == folder else { return }
            var content = content(of: tab)
            let present = Set(items.map(\.id))
            if content.readFolder != folder {
                recordRecent(folder)
                transferNote = nil
            }
            content.readFolder = folder
            content.folder = folderItem
            let isChanged = Set(content.items) != Set(items)
            content.items = items
            content.selection = content.selection.intersection(
                present.union(content.showsResults ? content.results.map(\.id) : []))
            let awaited = takeAwaitedSelection(of: tab, in: folder, among: items)
            if !awaited.isEmpty { content.selection = Set(awaited) }
            content.failure = nil
            content.ancestry = ancestry
            content.availableCapacity = capacity
            contents[tab] = content
            if let first = awaited.first { revealRequest = first }
            if !isReported || (isChanged && !content.isSearching) { searchSubfolders(in: tab) }
        } catch {
            guard latestLoads[tab] == number, layout.tab(tab)?.folder == folder else { return }
            await recover(tab, folder: folder, from: error)
        }
        updateWatches()
    }

    /// Keeps `folder`, which a tab shows from now on, for Go to Folder (ADR 0205); a folder
    /// in an archive is reached through its archive.
    private func recordRecent(_ folder: FileItem.ID) {
        guard ArchivePath(folder) == nil else { return }
        settings.recentFolders.record(folder)
    }

    /// Marks a tab's reading as noticed once it has gone on for `readingNoticeDelay`,
    /// when it is still reading the folder it opened.
    private func noticeReading(_ tab: TabModel.ID, number: Int) {
        guard isReading(tab) else { return }
        let delay = readingNoticeDelay
        Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard let self, latestLoads[tab] == number, isReading(tab) else { return }
            contents[tab, default: TabContent()].isReadingNoticed = true
        }
    }

    /// Lets go of what is kept of archives no tab shows any more, also of a
    /// listing that is still being read (ADR 0076).
    private func releaseArchivesNoLongerShown() {
        let shown = Set(layout.panes.flatMap(\.tabs).compactMap { ArchivePath($0.folder)?.archive })
        let archives = archives
        for archive in shownArchives.subtracting(shown) {
            Task { await archives?.releaseCache(of: archive) }
        }
        shownArchives = shown
    }

    /// Watches exactly the folders the panes' active tabs show; nothing once stopped, or
    /// while paused.
    func updateWatches() {
        releaseArchivesNoLongerShown()
        endSearchesOfClosedTabs()
        guard !isStopped, !isWatchingPaused else { return }
        let shown = Dictionary(
            layout.panes.map { ($0.activeTabID, $0.activeTab.folder) }
        ) { first, _ in first }
        for (tab, watch) in watches where shown[tab] != watch.folder {
            watch.cancel()
            watches[tab] = nil
        }
        for (tab, folder) in shown where watches[tab] == nil {
            let changes = watcher.changes(of: folder)
            let task = Task { [weak self] in
                for await _ in changes {
                    guard let self else { return }
                    await load(tab, isReported: true)
                }
            }
            let gitFollowing = gitStatus.map { model in Task { await model.follow(folder) } }
            watches[tab] = Watch(folder: folder, task: task, gitFollowing: gitFollowing)
        }
    }

    private func recover(_ tab: TabModel.ID, folder: FileItem.ID, from error: any Error) async {
        let failure = FileSystemError(error)
        let ancestry = content(of: tab).ancestry
        if case .notFound = failure, let index = await firstExisting(in: ancestry) {
            let removed = Set([folder] + ancestry[..<index])
            layout.updateTab(tab) { $0.history.removeItems(removed, fallback: ancestry[index]) }
            contents[tab] = TabContent()
            await load(tab)
            return
        }
        var content = TabContent()
        content.search = self.content(of: tab).search
        content.includesSubfolders = self.content(of: tab).includesSubfolders
        content.failure = failure
        content.readFolder = folder
        contents[tab] = content
    }

    private func firstExisting(in ancestry: [FileItem.ID]) async -> Int? {
        for (index, id) in ancestry.enumerated() where (try? await fileSystem.item(at: id)) != nil {
            return index
        }
        return nil
    }
}

extension BrowserState {
    /// Stops watching the folders the panes show and This Mac, as a window does once it
    /// closes. A transfer that runs goes on: closing a window does not stop a copy.
    public func stop() {
        isStopped = true
        for watch in watches.values { watch.cancel() }
        watches = [:]
        for tab in searches.keys { stopSearch(in: tab) }
        locationsWatch?.cancel()
        locationsWatch = nil
    }

    /// Stops watching the folders the panes show while the app is in the background, as
    /// iOS asks of file presenters (ADR 0120); `resumeWatching()` starts again.
    public func pauseWatching() {
        isWatchingPaused = true
        for watch in watches.values { watch.cancel() }
        watches = [:]
    }

    /// Reads the folders the panes show again, for what changed in the background, and
    /// watches them again (ADR 0120).
    public func resumeWatching() async {
        guard isWatchingPaused else { return }
        isWatchingPaused = false
        for pane in layout.panes {
            await load(pane.activeTabID)
        }
        updateWatches()
    }

    /// Reads the Locations again whenever a volume is mounted or ejected,
    /// which the watcher reports as a change of This Mac (ADR 0044).
    func watchLocations() {
        guard locationsWatch == nil, !isStopped else { return }
        let changes = watcher.changes(of: .computer)
        locationsWatch = Task { [weak self] in
            for await _ in changes {
                guard let self else { return }
                locations = (try? await fileSystem.locations()) ?? []
                await reloadFavorites()
            }
        }
    }
}
