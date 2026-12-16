import TreewiseCore

/// Items to select in a folder once it is shown.
struct AwaitedSelection {
    let folder: FileItem.ID
    let items: [FileItem.ID]
}

/// A selection asked for before its folder is read, as for a file another app asks Treewise
/// to show (ADR 0177).
extension BrowserState {
    /// Selects `items` in `tab` and scrolls to the first of them: at once when the tab shows
    /// them, otherwise once its folder is read. A folder already read that lacks one of
    /// them is read again, as a file just made may not have been heard of yet. Items the
    /// folder does not show after that, a hidden one while hidden files are off among them,
    /// are left out; when the tab moves to another folder first, nothing is selected.
    public func selectOnceShown(_ items: [FileItem.ID], in tab: TabModel.ID) async {
        guard let folder = layout.tab(tab)?.folder, !items.isEmpty else { return }
        awaitedSelections[tab] = AwaitedSelection(folder: folder, items: items)
        let content = content(of: tab)
        guard content.readFolder == folder else { return }
        let shown = shown(of: items, among: content.items)
        if let first = shown.first {
            contents[tab, default: TabContent()].selection = Set(shown)
            revealRequest = first
        }
        guard shown.count < items.count else {
            awaitedSelections[tab] = nil
            return
        }
        await load(tab)
    }

    /// The awaited items of `tab` that `items` of `folder` show, in the order asked for; none
    /// when nothing is awaited there. What was awaited is let go of, also for another folder.
    func takeAwaitedSelection(
        of tab: TabModel.ID, in folder: FileItem.ID, among items: [FileItem]
    ) -> [FileItem.ID] {
        guard let awaited = awaitedSelections.removeValue(forKey: tab), awaited.folder == folder
        else { return [] }
        return shown(of: awaited.items, among: items)
    }

    /// Those of `asked` the window shows of `items`, in the order asked for.
    private func shown(of asked: [FileItem.ID], among items: [FileItem]) -> [FileItem.ID] {
        let shown = Set(items.filter { settings.showsHiddenFiles || !$0.isHidden }.map(\.id))
        return asked.filter(shown.contains)
    }
}
