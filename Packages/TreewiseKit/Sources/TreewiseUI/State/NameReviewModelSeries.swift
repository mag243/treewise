import Foundation
import TreewiseCore

/// Never one name for two files: a series goes on from file to file through the list, and
/// of files that want one name the first has it (owner, 2026-12-21, ADR 0064).
extension NameReviewModel {
    /// Has every file whose name continues a series count on from the names of the files
    /// before it in the list, as if those were in the folder already. A file is made again
    /// only where its name is one an earlier file has, or where it counted on before, so a
    /// list without a series is left as it is.
    func numberSeriesOn() {
        let byID = Dictionary(items.map { ($0.id, $0) }) { first, _ in first }
        var given: [String] = []
        var givenKeys: Set<String> = []
        for entry in rows {
            let isGiven = entry.currentName.map { givenKeys.contains(Self.key($0)) } ?? false
            if let item = byID[entry.id], let moduleID = seriesModule(of: entry),
                isGiven || numberedOn.contains(entry.id)
            {
                refreshProposals(of: item, from: moduleID, after: given)
                if given.isEmpty {
                    numberedOn.remove(entry.id)
                } else {
                    numberedOn.insert(entry.id)
                }
            }
            guard let name = session?.entry(entry.id)?.currentName else { continue }
            given.append(ProposedName.diskName(fromShown: name))
            givenKeys.insert(Self.key(name))
        }
    }

    /// The first of the renames that want each name, which keeps it without a word.
    func firstOfEachName(_ renames: [BatchRename]) -> [FileItem.ID] {
        var seen: Set<String> = []
        return renames.filter { seen.insert(Self.key($0.to)).inserted }.map(\.item)
            .filter { conflicts[$0] == .duplicateInBatch }
    }

    /// The module whose pattern continues a series and made the name the entry shows.
    private func seriesModule(of entry: NameProposalSession.Entry) -> String? {
        entry.currentProposal?.moduleIDs.first { id in
            modules.first { $0.id == id }.flatMap(namingTemplate(of:))?.continuesASeries == true
        }
    }

    private static func key(_ name: String) -> String {
        ConflictResolver.comparisonKey(ProposedName.diskName(fromShown: name))
    }
}
