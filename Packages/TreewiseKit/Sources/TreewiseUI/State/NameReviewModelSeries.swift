import Foundation
import TreewiseCore

/// Never one name for two files: a series goes on from file to file through the list, and
/// of files that want one name the first has it (owner, 2026-12-21, ADR 0064).
extension NameReviewModel {
    /// Has every file whose name continues a series count on from the names of the files
    /// before it in the list, as if those were in the folder already. A file is made again
    /// only where its name is one an earlier file has, or where it counted on before, so a
    /// list without a series is left as it is; files whose names differ in another field,
    /// as the sender, keep their numbers.
    func numberSeriesOn() {
        let byID = Dictionary(items.map { ($0.id, $0) }) { first, _ in first }
        var given: [String] = []
        var givenKeys: Set<String> = []
        for entry in rows {
            let isGiven =
                entry.currentName.map {
                    givenKeys.contains(ProposedName.comparisonKey(ofShown: $0))
                } ?? false
            if let item = byID[entry.id], let moduleID = seriesModule(of: entry),
                isGiven || givenBefore[entry.id] != nil
            {
                refreshProposals(of: item, from: moduleID, after: given)
                givenBefore[entry.id] = given.isEmpty ? nil : given
            }
            guard let name = session?.entry(entry.id)?.currentName else { continue }
            given.append(ProposedName.diskName(fromShown: name))
            givenKeys.insert(ProposedName.comparisonKey(ofShown: name))
        }
    }

    /// The first of the renames that want each name, which has it without a word of the
    /// others: only what the folder has stands in its way.
    func firstOfEachName(_ renames: [BatchRename]) -> [BatchRename] {
        var seen: Set<String> = []
        return renames.filter { seen.insert(ProposedName.comparisonKey(ofShown: $0.to)).inserted }
            .filter { conflicts[$0.item] == .duplicateInBatch }
    }

    /// Whether an item that stays in the folder has `name`, which no rename gives up.
    func isTaken(_ name: String, besides renames: [BatchRename]) -> Bool {
        let key = ProposedName.comparisonKey(ofShown: name)
        return folderItems.contains { ProposedName.comparisonKey(ofShown: $0.name) == key }
            && !renames.contains { ProposedName.comparisonKey(ofShown: $0.from) == key }
    }

    /// The module whose pattern continues a series and made the name the entry shows.
    private func seriesModule(of entry: NameProposalSession.Entry) -> String? {
        entry.currentProposal?.moduleIDs.first { id in
            modules.first { $0.id == id }.flatMap(namingTemplate(of:))?.continuesASeries == true
        }
    }
}
