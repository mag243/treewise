import Foundation
import TreewiseCore

/// Never one name for two files: a series goes on from file to file through the list, and
/// of files that want one name the first has it (ADR 0064).
extension NameReviewModel {
    /// Has every file whose name continues a series count on from the names of the files
    /// before it in the list, as if those were in the folder already. A file is made again
    /// only where its name is one an earlier file has, or where it counted on before, so a
    /// list without a series is left as it is; files whose names differ in another field,
    /// as the sender, keep their numbers. Nor is one made again while the names before it
    /// that count in its series are the same: this runs at every key typed in a name.
    func numberSeriesOn() {
        let byID = Dictionary(items.map { ($0.id, $0) }) { first, _ in first }
        var given: [String] = []
        var givenKeys: Set<String> = []
        var series: [String: GivenInSeries] = [:]
        for entry in rows {
            let isGiven =
                entry.currentName.map {
                    givenKeys.contains(ProposedName.comparisonKey(ofShown: $0))
                } ?? false
            if let item = byID[entry.id], let (moduleID, template) = seriesModule(of: entry),
                isGiven || givenBefore[entry.id] != nil
            {
                let counting = series[
                    moduleID,
                    default: GivenInSeries(template.countsInSeries(fixed: folderValues))
                ].names(in: given)
                if counting != givenBefore[entry.id] ?? [] {
                    refreshProposals(of: item, from: moduleID, after: counting)
                    givenBefore[entry.id] = counting.isEmpty ? nil : counting
                }
            }
            guard let name = session?.entry(entry.id)?.currentName else { continue }
            given.append(ProposedName.diskName(fromShown: name))
            givenKeys.insert(ProposedName.comparisonKey(ofShown: name))
        }
    }

    /// The names before a row that count in one module's series, each looked at once.
    private struct GivenInSeries {
        private let counts: (String) -> Bool
        private var names: [String] = []
        private var lookedAt = 0

        init(_ counts: @escaping (String) -> Bool) { self.counts = counts }

        /// Those of `given` that count; `given` only grows between calls.
        mutating func names(in given: [String]) -> [String] {
            names += given[lookedAt...].filter { counts(ProposedName.stem(of: $0)) }
            lookedAt = given.count
            return names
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

    /// The module whose pattern continues a series and made the name the entry shows, with
    /// that pattern.
    private func seriesModule(of entry: NameProposalSession.Entry) -> (id: String, NameTemplate)? {
        entry.currentProposal?.moduleIDs.lazy.compactMap { id in
            self.modules.first { $0.id == id }.flatMap(self.namingTemplate(of:)).flatMap {
                $0.continuesASeries ? (id, $0) : nil
            }
        }.first
    }
}
