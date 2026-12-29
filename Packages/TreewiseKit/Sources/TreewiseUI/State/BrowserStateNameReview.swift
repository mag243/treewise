import Foundation
import TreewiseCore
import TreewiseFileSystem
import TreewiseModuleInterface

extension BrowserState {
    /// Whether names can be suggested for what the focused pane shows.
    public var canSuggestNames: Bool { operations != nil && canAddItems && shownArchive == nil }

    /// A review of the selection's files, or of the focused folder's files when nothing is
    /// selected; with only folders selected, of the first one's files (ADR 0137).
    public func makeNameReview(
        host: any AddOnHosting, store: any FolderSettingsStoring
    ) async -> NameReviewModel? {
        let selected = selectedItems
        if !selected.isEmpty, let folder = selected.first(where: \.isContainer),
            selected.allSatisfy(\.isContainer)
        {
            return await makeNameReview(of: [], in: folder, host: host, store: store)
        }
        return await makeNameReview(of: selected, host: host, store: store)
    }

    /// A review of the focused folder's files, whatever is selected: in a full folder a
    /// right click nearly always lands on a file and selects it.
    public func makeFolderNameReview(
        host: any AddOnHosting, store: any FolderSettingsStoring
    ) async -> NameReviewModel? {
        await makeNameReview(of: [], host: host, store: store)
    }

    /// Whether names can be suggested by example of the selection: it holds the fewest
    /// files a pattern is recognized in (ADR 0175).
    public var canSuggestNamesByExample: Bool {
        canSuggestNames
            && selectedItems.count(where: { !$0.isContainer }) >= PatternFit.minimumFits
    }

    /// A review of the focused folder's files with the pattern recognized in the selected
    /// files, or nil when those are too few (ADR 0175).
    public func makeExampleNameReview(
        host: any AddOnHosting, store: any FolderSettingsStoring
    ) async -> NameReviewModel? {
        guard canSuggestNamesByExample else { return nil }
        return await makeNameReview(
            of: [], examples: selectedItems.filter { !$0.isContainer }, host: host, store: store)
    }

    /// Whether proposals can be asked for while renaming this item: one file in a folder
    /// whose items can change (ADR 0066).
    public func canSuggestName(for item: FileItem) -> Bool {
        canSuggestNames && !item.isContainer && item.canBeRenamedOrTrashed
    }

    /// The proposals for one file being renamed, as a review of that file alone (ADR 0066).
    public func makeNameProposals(
        for item: FileItem, host: any AddOnHosting, store: any FolderSettingsStoring
    ) async -> NameReviewModel? {
        guard canSuggestName(for: item) else { return nil }
        return await makeNameReview(of: [item], host: host, store: store)
    }

    private func makeNameReview(
        of selection: [FileItem], examples: [FileItem] = [], host: any AddOnHosting,
        store: any FolderSettingsStoring
    ) async -> NameReviewModel? {
        guard let folder = try? await fileSystem.item(at: layout.focusedPane.activeTab.folder)
        else { return nil }
        return await makeNameReview(
            of: selection, examples: examples, in: folder, host: host, store: store)
    }

    func makeNameReview(
        of selection: [FileItem], examples: [FileItem] = [], in folder: FileItem,
        isToBeMade: Bool = false, host: any AddOnHosting, store: any FolderSettingsStoring
    ) async -> NameReviewModel? {
        guard let operations else { return nil }
        let builder = NameRequestBuilder()
        // Read when the review starts, not now (ADR 0161).
        let settings = settings
        return NameReviewModel(
            folder: folder, scope: selection.isEmpty ? .wholeFolder : .selection,
            selection: selection, examples: examples, isToBeMade: isToBeMade,
            dependencies: .init(
                operations: operations, host: host, store: store,
                defaultPattern: settings.defaultNamePattern,
                personalDataInNames: settings.personalDataInNames,
                addOns: settings.addOns,
                licence: { [licences] in licences?.context() ?? .none },
                savedPatterns: { [settings] in settings.savedPatterns },
                savePattern: { [settings] name, text in
                    if case .failure(let problem) = settings.savedPatterns.save(
                        name: name, text: text)
                    {
                        return problem
                    }
                    return nil
                },
                changeSavedPattern: { [settings] id, text in
                    settings.savedPatterns.change(id, to: text)
                },
                makeRequest: { item, siblings in
                    await Task.detached { builder.request(for: item, siblings: siblings) }.value
                },
                makeContentRequest: { item, needed, pages in
                    // Reading a PDF takes time, so it happens away from the main actor.
                    await Task.detached {
                        builder.contentRequest(for: item, neededContent: needed, pages: pages)
                    }.value
                },
                contentValues: contentValues,
                recognition: { [settings] in settings.recognition },
                keepSender: { [settings] document, names in
                    settings.recognition.setSender(inDocument: document, inNames: names)
                },
                readsContents: { [settings] in settings.showedContentsNotice },
                folderTemplates: folderTemplates))
    }

    /// Registers the undo of what a review applied, and shows the new names.
    /// Returns the step's mark, nil when nothing was changed.
    @discardableResult
    public func finishNameReview(
        _ outcome: BatchRenameOutcome, undoManager: UndoManager?
    ) async -> UndoMark? {
        // A file left under a temporary name is a change too, which Undo Rename puts back.
        guard !outcome.renamed.isEmpty || outcome.failure?.leftUnderTemporaryName != nil
        else { return nil }
        let step = registerUndo(
            Task { outcome.undo }, name: Self.actionName("Rename"), undoManager: undoManager,
            touching: outcome.undo.foldersMovedInto)
        await noteRenamed(outcome)
        await relocateFavorites(outcome.renamed.map { ($0.original, $0.item.id) })
        await reloadShownFolders()
        return step
    }

    /// Tells in which folders a batch renamed items (ADR 0112).
    func noteRenamed(_ outcome: BatchRenameOutcome) async {
        await noteChanged(
            outcome.undo.foldersMovedInto, gone: Set(outcome.renamed.map(\.original)),
            arrived: outcome.renamed.map(\.item))
    }
}
