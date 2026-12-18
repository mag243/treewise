import Foundation
import TreewiseCore

/// What the review knows of each sender's right spelling (ADR 0171).
extension NameReviewModel {
    /// The right spelling of each sender: the user's sender names in the Recognition list,
    /// else what the documents read here gave.
    func senderSpellings() -> SenderSpellings {
        let documents = foundInContents.values.flatMap(\.values).compactMap { found -> String? in
            guard case .text(let sender) = found.values["sender"] else { return nil }
            return sender
        }
        return SenderSpellings(
            kept: dependencies.recognition().senders, documents: documents)
    }

    /// The parts the folder's names give the sender, by the first of `templates` each name
    /// fits, which say which short form of a sender the folder uses.
    func senderForms(templates: [NameTemplate]) -> [String] {
        let fixed = folderValues
        return folderNames.stems.compactMap { stem in
            for template in templates {
                let marks = template.fieldMarks(in: stem, fixed: fixed)
                guard !marks.isEmpty else { continue }
                return marks.first { $0.key == "sender" }.map { String(stem[$0.range]) }
            }
            return nil
        }
    }

    /// The most patterns whose reading of the folder's names is kept.
    private static let mostSeriesNamesKept = 8

    /// The folder's names with those that nearly fit `template` written right, so they
    /// count in their series (ADR 0064): made once for a pattern and the folder's names, as
    /// every name that does not fit is tried.
    func seriesNames(for template: NameTemplate) -> FolderNames {
        if let made = seriesNamesByPattern[template.text] { return made }
        let made = folderNames.writtenRight(by: template, fixed: folderValues)
        // A pattern being typed is a new one at every key.
        if seriesNamesByPattern.count >= Self.mostSeriesNamesKept { seriesNamesByPattern = [:] }
        seriesNamesByPattern[template.text] = made
        return made
    }
}
