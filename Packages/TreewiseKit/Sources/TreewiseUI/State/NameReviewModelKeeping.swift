import Foundation
import TreewiseCore

/// Keeping one's own spelling where a row repairs it, so it becomes the right one (ADR 0171).
extension NameReviewModel {
    /// What keeping a row's own spelling keeps.
    private enum Keeping {
        /// A kind of document's word, written into these modules' patterns.
        case kind(word: String, moduleIDs: [String])
        /// A sender as the name writes it, for the sender spelled `right`.
        case sender(written: String, right: String)

        var written: String {
            switch self {
            case .kind(let word, _): word
            case .sender(let written, _): written
            }
        }
    }

    /// The spelling a row's repair would replace and the user can keep as the right one: the
    /// word its name names its kind of document with, or its sender as the name writes it;
    /// nil for a row without such a repair.
    public func keepableSpelling(of id: FileItem.ID) -> String? {
        keeping(id)?.written
    }

    /// Keeps the spelling a row's repair would replace as the right one: a kind's word in the
    /// patterns of the modules that read it, a sender's as a sender name in the Recognition
    /// list, so the folder's other names are repaired to it instead.
    public func keepSpelling(of id: FileItem.ID) async {
        switch keeping(id) {
        case .kind(let word, let moduleIDs):
            for moduleID in moduleIDs {
                guard let module = modules.first(where: { $0.id == moduleID }),
                    let text = module.template?.keeping(kindWord: word, language: kindLanguage)
                else { continue }
                await setTemplate(moduleID, to: text)
            }
        case .sender(let written, let right):
            // A sender name already kept for that sender is changed, not added beside it.
            let kept = dependencies.recognition().senders.first {
                SenderSpellings.sameSender($0.inNames, right)
            }
            dependencies.keepSender(kept?.inDocument ?? right, written)
            replan()
        case nil:
            break
        }
    }

    private func keeping(_ id: FileItem.ID) -> Keeping? {
        guard let plan = plans[id], let repair = plan.repair,
            let item = items.first(where: { $0.id == id })
        else { return nil }
        let shown = ProposedName.shownName(fromDisk: item.name)
        switch repair.repair {
        case .kind: return keepingKind(of: shown, kind: item.kind)
        case .spelling: return keepingSender(of: shown, repaired: repair.name, kind: item.kind)
        default: return nil
        }
    }

    private func keepingKind(of shown: String, kind: ItemKind) -> Keeping? {
        let name = ProposedName.repairingSpaces(in: shown) ?? shown
        let stem = FileName.split(name, kind: kind).0
        var word: String?
        var moduleIDs: [String] = []
        for module in modules where module.isOn {
            guard let found = namingTemplate(of: module)?.kindWord(in: stem, fixed: folderValues)
            else { continue }
            word = word ?? found
            moduleIDs.append(module.id)
        }
        return word.map { .kind(word: $0, moduleIDs: moduleIDs) }
    }

    /// The sender as the name writes it and as the repair spells it, without the words the
    /// two share at their end.
    private func keepingSender(of shown: String, repaired: String, kind: ItemKind) -> Keeping? {
        let stem = FileName.split(shown, kind: kind).0
        let repairedStem = FileName.split(repaired, kind: kind).0
        for module in modules where module.isOn {
            guard let template = namingTemplate(of: module),
                let written = Self.sender(in: stem, template: template, fixed: folderValues),
                let right = Self.sender(in: repairedStem, template: template, fixed: folderValues)
            else { continue }
            var writtenWords = written.split(separator: " ")
            var rightWords = right.split(separator: " ")
            while writtenWords.count > 1, rightWords.count > 1,
                writtenWords.last == rightWords.last
            {
                writtenWords.removeLast()
                rightWords.removeLast()
            }
            let kept = writtenWords.joined(separator: " ")
            let spelled = rightWords.joined(separator: " ")
            // A short form is the folder's choice, not a spelling to keep everywhere; the
            // same letters in other words, as with a hyphen, are a spelling.
            guard
                writtenWords.count == rightWords.count
                    || SenderSpellings.sameSender(kept, spelled)
            else { return nil }
            return .sender(written: kept, right: spelled)
        }
        return nil
    }

    private static func sender(in stem: String, template: NameTemplate, fixed: [String: String])
        -> String?
    {
        template.fieldMarks(in: stem, fixed: fixed).first { $0.key == "sender" }.map {
            String(stem[$0.range])
        }
    }
}
