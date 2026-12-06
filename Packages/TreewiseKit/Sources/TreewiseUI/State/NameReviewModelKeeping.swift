import Foundation
import TreewiseCore

/// Keeping one's own spelling where a row repairs it, so it becomes the right one (ADR 0171).
extension NameReviewModel {
    /// The word a row's repair would replace and the user can keep as the right one: the
    /// word its name names its kind of document with; nil for a row without such a repair.
    public func keepableSpelling(of id: FileItem.ID) -> String? {
        keepable(id)?.word
    }

    /// Keeps the word a row's repair would replace as the right one: written into the
    /// patterns of the modules whose kind of document it names, so the folder's other names
    /// are repaired to it instead.
    public func keepSpelling(of id: FileItem.ID) async {
        guard let (word, moduleIDs) = keepable(id) else { return }
        for moduleID in moduleIDs {
            guard let module = modules.first(where: { $0.id == moduleID }),
                let text = module.template?.keeping(kindWord: word, language: kindLanguage)
            else { continue }
            await setTemplate(moduleID, to: text)
        }
    }

    /// The word a row's kind repair replaces, with the modules whose patterns read it as a
    /// kind.
    private func keepable(_ id: FileItem.ID) -> (word: String, moduleIDs: [String])? {
        guard plans[id]?.repair?.repair == .kind,
            let item = items.first(where: { $0.id == id })
        else { return nil }
        let shown = ProposedName.shownName(fromDisk: item.name)
        let name = ProposedName.repairingSpaces(in: shown) ?? shown
        let stem = FileName.split(name, kind: item.kind).0
        var word: String?
        var moduleIDs: [String] = []
        for module in modules where module.isOn {
            guard let found = namingTemplate(of: module)?.kindWord(in: stem, fixed: folderValues)
            else { continue }
            word = word ?? found
            moduleIDs.append(module.id)
        }
        return word.map { ($0, moduleIDs) }
    }
}
