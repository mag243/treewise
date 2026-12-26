import TreewiseUI

/// What the field finds, over the lists of the window that chooses a folder (ADR 0204). A
/// click marks a folder, a double-click takes it.
@MainActor
enum ChooserResults {
    /// The list of `model`'s field while it is open; `choose` takes the folder marked.
    static func make(
        for model: FolderChooserModel, choose: @escaping () -> Void
    ) -> FolderResults {
        let results = FolderResults(model: model.field)
        results.isOpen = { model.isFieldOpen }
        results.list.onClick = { row, event in
            model.field.mark(row.id)
            if event?.clickCount ?? 2 > 1 { choose() }
        }
        return results
    }
}
