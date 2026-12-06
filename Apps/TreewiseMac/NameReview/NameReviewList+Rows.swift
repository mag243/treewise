import AppKit
import TreewiseCore
import TreewiseUI

/// How the overview's list follows the review row by row (ADR 0172): rows that come or go
/// are inserted and removed, and a change shows only in the rows whose look it changes.
extension NameReviewList {
    /// A child of the outline's top: a file's row or the group of names that fit.
    private enum Top: Hashable {
        case row(FileItem.ID)
        case group
    }

    /// The look of the row of `id`, kept from when the outline first asked for it, with
    /// what it came from, so a later change of that shows.
    func look(of id: FileItem.ID) -> NameReviewRowLook? {
        if let look = looks[id] { return look }
        guard let entry = model.session?.entry(id) else { return nil }
        let input = NameReviewRowInput(
            entry: entry, isSelected: id == model.selectedID, conflict: model.conflicts[id],
            isReading: model.readingCount > 0)
        let look = NameReviewRowLook(entry, isSelected: input.isSelected, model: model)
        inputs[id] = input
        looks[id] = look
        return look
    }

    /// Makes `ids` the rows above the line and `hidden` those in the group: loads them
    /// where the outline shows none yet, and else removes and inserts what differs, in
    /// both places, so the rows that stay keep their views.
    func place(_ ids: [FileItem.ID], hidden: [FileItem.ID]) {
        let (oldIDs, oldHidden) = (shownIDs, shownHidden)
        shownIDs = ids
        shownHidden = hidden
        let stays = Set(ids + hidden)
        for id in oldIDs + oldHidden where !stays.contains(id) { forget(id) }
        // A row that changes places is another row to the outline.
        let (wasAbove, isAbove) = (Set(oldIDs), Set(ids))
        for id in stays where wasAbove.contains(id) != isAbove.contains(id) { items[id] = nil }
        guard !oldIDs.isEmpty || !oldHidden.isEmpty else {
            outline.reloadData()
            return widthChanged()
        }
        let top = { (ids: [FileItem.ID], hidden: [FileItem.ID]) -> [Top] in
            ids.map(Top.row) + (hidden.isEmpty ? [] : [.group])
        }
        outline.beginUpdates()
        apply(top(ids, hidden).difference(from: top(oldIDs, oldHidden)), inParent: nil)
        if !oldHidden.isEmpty, !hidden.isEmpty {
            apply(hidden.difference(from: oldHidden), inParent: fittingGroup)
        }
        outline.endUpdates()
        widthChanged()
    }

    private func forget(_ id: FileItem.ID) {
        items[id] = nil
        looks[id] = nil
        inputs[id] = nil
    }

    /// Removes and inserts the children of `parent` as `difference` says: its removals are
    /// places among the children as they were, its insertions among them as they become.
    private func apply<Child>(_ difference: CollectionDifference<Child>, inParent parent: Any?) {
        var removed = IndexSet()
        var inserted = IndexSet()
        for change in difference {
            switch change {
            case .remove(let offset, _, _): removed.insert(offset)
            case .insert(let offset, _, _): inserted.insert(offset)
            }
        }
        if !removed.isEmpty { outline.removeItems(at: removed, inParent: parent) }
        if !inserted.isEmpty { outline.insertItems(at: inserted, inParent: parent) }
    }

    /// Works out the look of each row whose input changed, and of the selected row, shows
    /// it in the row's view where the outline has made one, and has the outline ask the
    /// height of the rows whose names or side changed.
    func showChangedRows() {
        guard let session = model.session else { return }
        let (selected, conflicts) = (model.selectedID, model.conflicts)
        let isReading = model.readingCount > 0
        var grown = IndexSet()
        for id in shownIDs + shownHidden {
            guard let entry = session.entry(id) else { continue }
            let input = NameReviewRowInput(
                entry: entry, isSelected: id == selected, conflict: conflicts[id],
                isReading: isReading)
            guard input.isSelected || inputs[id] != input else { continue }
            inputs[id] = input
            // A row the outline never asked for has no look to change.
            guard let old = looks[id] else { continue }
            let look = NameReviewRowLook(entry, isSelected: input.isSelected, model: model)
            guard look != old else { continue }
            looks[id] = look
            let row = row(of: id)
            guard row >= 0 else { continue }
            (outline.view(atColumn: 0, row: row, makeIfNecessary: false) as? NameReviewRowView)?
                .show(look)
            if look.content != old.content { grown.insert(row) }
        }
        measureRows(grown)
    }
}
