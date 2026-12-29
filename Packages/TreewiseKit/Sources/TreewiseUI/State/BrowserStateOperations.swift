import Foundation
import TreewiseCore

extension BrowserState {
    /// The selected items of the focused pane's active tab, in list order.
    public var selectedItems: [FileItem] {
        let tab = layout.focusedPane.activeTabID
        let selection = content(of: tab).selection
        return visibleItems(of: tab).filter { selection.contains($0.id) }
    }

    /// Whether the selection is one item that can be renamed.
    public var canRenameSelection: Bool {
        let items = selectedItems
        return items.count == 1 && items.allSatisfy(\.canBeRenamedOrTrashed)
    }

    /// Whether the selection has items and all of them can go to the Trash.
    public var canTrashSelection: Bool {
        let items = selectedItems
        return !items.isEmpty && items.allSatisfy(\.canBeRenamedOrTrashed)
    }

    /// Whether the selection has items and all of them can be cut.
    public var canCutSelection: Bool {
        let items = selectedItems
        return !items.isEmpty && items.allSatisfy(\.isMovable)
    }

    /// Whether the selection has items and all of them can be copied, also
    /// out of an archive (ADR 0076).
    public var canCopySelection: Bool {
        let items = selectedItems
        return !items.isEmpty && items.allSatisfy(\.isCopyable)
    }

    /// Puts the selection on the clipboard to be moved (⌘X), unless an item
    /// of it cannot be moved.
    public func cutSelection() {
        guard canCutSelection else { return }
        clipboard = ClipboardModel(items: selectedItems, mode: .cut)
    }

    /// Puts the selection on the clipboard to be copied (⌘C), unless an item
    /// of it cannot be copied.
    public func copySelection() {
        guard canCopySelection else { return }
        clipboard = ClipboardModel(items: selectedItems, mode: .copy)
    }

    /// Pastes the clipboard into the focused pane's folder (⌘V): cut items
    /// move and leave the clipboard empty, copied items stay on it.
    public func paste(resolver: any ConflictResolving, undoManager: UndoManager?) async {
        guard let clipboard, canAddItems else { return }
        let folder = layout.focusedPane.activeTab.folder
        let done = await transfer(
            clipboard.items, to: folder,
            mode: await pasteMode(of: clipboard.items, into: folder, cut: clipboard.mode == .cut),
            resolver: resolver, undoManager: undoManager)
        if done && clipboard.mode == .cut { self.clipboard = nil }
    }

    /// Pastes items from outside Treewise, such as files copied in Finder, into
    /// the focused pane's folder; they are always copied.
    public func pasteItems(
        _ items: [FileItem], resolver: any ConflictResolving, undoManager: UndoManager?
    ) async {
        guard canAddItems else { return }
        let folder = layout.focusedPane.activeTab.folder
        await transfer(items, to: folder, mode: .copy, resolver: resolver, undoManager: undoManager)
    }

    /// Drops items on a folder: they move or copy as the drag rules decide
    /// (ADR 0003); nothing happens where they may not be dropped.
    public func drop(
        _ items: [FileItem], onto target: FileItem, modifiers: DropModifiers,
        resolver: any ConflictResolving,
        undoManager: UndoManager?
    ) async {
        let ancestry = (try? await fileSystem.ancestorIDs(of: target.id)) ?? []
        guard
            let mode = TransferPlanner.plan(
                items: items, target: target, modifiers: modifiers, ancestry: { _ in ancestry })
        else { return }
        await transfer(
            items, to: target.id, mode: mode, resolver: resolver, undoManager: undoManager)
    }

    /// Moves the items on the clipboard into the focused pane's folder, also
    /// when they were copied, and empties the clipboard: ⌥⌘V (ADR 0022).
    public func moveHere(resolver: any ConflictResolving, undoManager: UndoManager?) async {
        guard let clipboard, canAddItems else { return }
        let folder = layout.focusedPane.activeTab.folder
        let done = await transfer(
            clipboard.items, to: folder,
            mode: await pasteMode(of: clipboard.items, into: folder, cut: true),
            resolver: resolver, undoManager: undoManager)
        if done { self.clipboard = nil }
    }

    /// How items land in a folder: cut items move, unless that would cross
    /// the edge of an archive (ADR 0078).
    private func pasteMode(of items: [FileItem], into folder: FileItem.ID, cut: Bool) async
        -> TransferMode
    {
        guard let target = try? await fileSystem.item(at: folder) else {
            return cut ? .move : .copy
        }
        return TransferPlanner.pasteMode(of: items, onto: target, cut: cut)
    }

    /// Stops the running transfer after the item in progress; a partial copy
    /// of that item is removed, what was done before stays done and undoable.
    public func cancelOperation() {
        runningControl?.stop()
        runningTransfer?.cancel()
    }

    /// Holds the running transfer at its next file or block (ADR 0026).
    public func pauseOperation() {
        guard let runningControl else { return }
        runningControl.pause()
        isPaused = true
    }

    /// Lets a paused transfer go on.
    public func resumeOperation() {
        runningControl?.resume()
        isPaused = false
    }

    /// Passes a transfer's progress on to `progress` while that transfer
    /// runs; progress arriving after it ended is dropped, so it cannot bring
    /// the panel back.
    func reporter() -> @Sendable (OperationProgress) -> Void {
        { [weak self] progress in
            Task { @MainActor in
                guard let self, self.runningTransfer != nil else { return }
                self.progress = progress
            }
        }
    }

    /// Creates "untitled folder" in the focused pane's folder and selects it,
    /// so the list can start renaming it.
    @discardableResult
    public func newFolder(undoManager: UndoManager?, locale: Locale = .current) async -> FileItem? {
        guard canAddItems else { return nil }
        let folder = layout.focusedPane.activeTab.folder
        if let place = ArchivePath(folder) {
            return await newFolderInArchive(at: place, undoManager: undoManager, locale: locale)
        }
        let result = await perform(name: Self.actionName("New Folder"), undoManager: undoManager) {
            try await $0.createUntitledFolder(in: folder, locale: locale)
        }
        selectInFocusedTab(result?.items ?? [])
        renameRequest = result?.items.first?.id
        return result?.items.first
    }

    /// Makes the folders of a template's tree in `folder`, as one step for Undo (ADR 0091),
    /// and says what it made and left out.
    @discardableResult
    public func createFolders(
        making tree: FolderTree, in folder: FileItem.ID, undoManager: UndoManager?
    ) async -> FolderTemplateOutcome? {
        var outcome: FolderTemplateOutcome?
        _ = await perform(
            name: Self.actionName("New Folders from Template"), undoManager: undoManager
        ) {
            let made = try await $0.createFolders(making: tree, in: folder)
            outcome = made
            return made.result
        }
        return outcome
    }

    /// Renames an item, unless it is one that keeps its name (ADR 0049); a name over two
    /// lines goes on one (ADR 0018).
    public func rename(_ item: FileItem, to name: String, undoManager: UndoManager?) async {
        let name = FileName.onOneLine(name)
        guard name != item.name, item.canBeRenamedOrTrashed else { return }
        if let place = ArchivePath(item.id) {
            await renameInArchive(item, at: place, to: name, undoManager: undoManager)
            return
        }
        let result = await perform(
            name: Self.actionName("Rename"), undoManager: undoManager,
            touching: Set([item.parentID].compactMap(\.self))
        ) { try await $0.rename(item, to: name) }
        if let renamed = result?.items.first {
            await relocateFavorites([(item.id, renamed.id)])
            replaceResult(item.id, with: renamed)
        }
        selectInFocusedTab(result?.items ?? [])
    }

    /// Moves the focused pane's selection to the Trash (⌘⌫), unless an item
    /// of it cannot go there (ADR 0049).
    public func moveSelectionToTrash(undoManager: UndoManager?) async {
        guard canTrashSelection else { return }
        let items = selectedItems
        let ids = items.map(\.id)
        let places = items.compactMap { ArchivePath($0.id) }
        if !places.isEmpty {
            if await removeFromArchive(places, undoManager: undoManager) {
                clipboard = clipboard?.removing(Set(ids))
            }
            return
        }
        let trashed = await perform(
            name: Self.actionName("Move to Trash"), undoManager: undoManager,
            touching: Set(items.compactMap(\.parentID)),
            whenFailing: { offerToDeletePermanently(items, after: $0) },
            { try await $0.moveToTrash(ids) })
        guard let trashed else { return }
        let gone = Set(trashed.handled)
        clipboard = clipboard?.removing(gone)
        removeResults(gone)
        moveTabs(awayFrom: items.filter { gone.contains($0.id) })
        await reloadShownFolders()
    }

    /// Takes removed items out of every tab's history; a tab that shows one of
    /// them, or a folder inside one, goes to the folder the item was in.
    func moveTabs(awayFrom removed: [FileItem]) {
        let ids = Set(removed.map(\.id))
        for tab in layout.panes.flatMap(\.tabs) {
            let ancestry = content(of: tab.id).ancestry
            let gone = removed.first { $0.id == tab.folder || ancestry.contains($0.id) }
            let fallback = gone?.parentID ?? tab.folder
            guard !ids.contains(fallback) else { continue }
            layout.updateTab(tab.id) { $0.history.removeItems(ids, fallback: fallback) }
            if gone != nil { contents[tab.id] = TabContent() }
        }
    }

    @discardableResult
    private func transfer(
        _ items: [FileItem], to folder: FileItem.ID, mode: TransferMode,
        resolver: any ConflictResolving,
        undoManager: UndoManager?
    ) async -> Bool {
        if folder.isInsideArchive {
            return await transferIntoArchive(
                items, to: folder, mode: mode, resolver: resolver, undoManager: undoManager)
        }
        // A paste has no drop rules before it; items may come from outside Treewise.
        guard items.allSatisfy({ mode == .move ? $0.isMovable : $0.isCopyable }) else {
            return false
        }
        let name = Self.actionName(mode == .move ? "Move" : "Copy")
        let control = TransferControl()
        let result = await runInTurn(control: control, progress: nil) {
            await self.perform(
                name: name, undoManager: undoManager,
                touching: mode == .move ? Set(items.compactMap(\.parentID)) : []
            ) { operations in
                try await operations.transfer(
                    items, to: folder, mode: mode, resolver: resolver,
                    progress: self.reporter(), control: control)
            }
        }
        if mode == .move, let result {
            let left = Set(result.handled).subtracting(result.items.map(\.id))
            removeResults(left)
            clipboard = clipboard?.removing(left)
            await relocateFavorites(Array(zip(result.handled, result.items.map(\.id))))
        }
        if layout.focusedPane.activeTab.folder == folder { selectInFocusedTab(result?.items ?? []) }
        if let result, !result.items.isEmpty {
            settings.recentTargets.record(target: folder, sources: items.compactMap(\.parentID))
            await noteTransfer(of: result.items, to: folder, mode: mode)
        }
        return result != nil && result?.failure == nil
    }

    /// Runs `work` as the window's transfer, after every transfer queued before it: a
    /// window runs one at a time, however many wait. While it runs, `control` pauses and
    /// stops it and `progress` starts at `initial`; once it ends both are cleared, before
    /// the next one starts.
    func runInTurn(
        control: TransferControl, progress initial: OperationProgress?,
        _ work: @escaping @MainActor () async -> OperationResult?
    ) async -> OperationResult? {
        let previous = queuedTransfer
        let turn = Task { @MainActor [weak self] () -> OperationResult? in
            _ = await previous?.value
            guard let self else { return nil }
            let task = Task { @MainActor in await work() }
            runningTransfer = task
            runningControl = control
            progress = initial
            let result = await task.value
            runningTransfer = nil
            runningControl = nil
            progress = nil
            isPaused = false
            return result
        }
        queuedTransfer = turn
        let result = await turn.value
        if queuedTransfer == turn { queuedTransfer = nil }
        return result
    }

    /// Performs an operation, registers its undo and reads the folders shown again; on a
    /// failure, `whenFailing` runs before the failure shows, so that what an alert offers
    /// with it is there as the alert is built. The folders its items are in now, and
    /// `touching`, where it took the items it handled from, are told as changed, by it and by
    /// its undo (ADR 0112). Returns `nil` when the operation failed before it changed anything; one that
    /// failed later has its failure in the result.
    @discardableResult
    func perform(
        name: String, undoManager: UndoManager?, touching: Set<FileItem.ID> = [],
        whenFailing: (FileSystemError) -> Void = { _ in },
        _ operation: (any FileOperating) async throws -> OperationResult
    ) async -> OperationResult? {
        guard let operations else { return nil }
        transferNote = nil
        do {
            let result = try await operation(operations)
            if let failure = result.failure { whenFailing(failure) }
            failure = result.failure
            let touched = touching.union(result.items.compactMap(\.parentID))
            registerUndo(
                Task { result.undo }, name: name, undoManager: undoManager, touching: touched)
            await noteChanged(
                touched, gone: touching.isEmpty ? [] : Set(result.handled), arrived: result.items)
            await reloadShownFolders()
            return result
        } catch {
            let failure = FileSystemError(error)
            whenFailing(failure)
            self.failure = failure
            // A stopped or failed operation may have changed some of them.
            await noteChanged(touching)
            await reloadShownFolders()
            return nil
        }
    }

    /// Tells every window, and the lists of slow locations, that the entries of `folders`
    /// changed. The lists leave out what is `gone` and show what `arrived` before the
    /// provider answers.
    func noteChanged(
        _ folders: Set<FileItem.ID>, gone: Set<FileItem.ID> = [], arrived: [FileItem] = []
    ) async {
        folderChanges.note(folders)
        await catalogs?.note(CatalogChange(folders: folders, gone: gone, arrived: arrived))
    }

    func selectInFocusedTab(_ items: [FileItem]) {
        guard !items.isEmpty else { return }
        setSelection(Set(items.map(\.id)), in: layout.focusedPane.activeTabID)
        revealRequest = items[0].id
    }

    func reloadShownFolders() async {
        await reloadFavorites()
        for pane in layout.panes {
            await load(pane.activeTabID)
        }
    }

    /// The name of an undoable action, as the Edit menu shows it after "Undo".
    static func actionName(_ key: String.LocalizationValue) -> String {
        String(localized: key, bundle: .module)
    }
}
