import Foundation
import TreewiseCore
import TreewiseModuleInterface

/// Turns an add-on's advice into folders on disk (ADR 0189): a place whose folder is not there
/// is dropped, unless a folder template has it.
struct FilingDestinations {
    let fileSystem: any FileSystemProviding
    /// The folders the user pointed at, by their ids.
    let roots: [String: FileItem.ID]
    let templates: [FolderTemplate]

    /// The proposal for `item`. One that lost a place it was sure of is sure of none: the
    /// folder it left out may have been the one.
    func proposal(for item: FileItem, by advice: FilingAdvice) async -> FilingProposal {
        var destinations: [FilingDestination] = []
        var sureness = advice.sureness
        let decisive: Int =
            switch advice.sureness {
            case .ofOne: 1
            case .ofOneOfThree: FilingSureness.severalPlaces
            case .ofNone: 0
            }
        for (index, place) in advice.places.enumerated() {
            if let destination = await destination(place, in: place.year) {
                destinations.append(destination)
            } else if index < decisive {
                sureness = .ofNone
            }
        }
        // Where the document gives two years, the same folder in the other one comes next.
        if let first = advice.places.first, let other = first.otherYear,
            let destination = await destination(first, in: other),
            !destinations.contains(where: { $0.folder == destination.folder })
        {
            let next = sureness == .ofOneOfThree ? FilingSureness.severalPlaces : 1
            destinations.insert(destination, at: min(next, destinations.count))
        }
        return FilingProposal(
            item: item, sureness: destinations.isEmpty ? .ofNone : sureness,
            destinations: destinations, sender: advice.sender)
    }

    /// The place's folder in `year`, or nil when it is missing and no template has it.
    private func destination(_ place: FilingPlace, in year: Int?) async -> FilingDestination? {
        guard let root = roots[place.id] else { return nil }
        let path = place.folders(in: year)
        guard !path.contains(where: { $0.contains(FilingPlace.yearMark) }) else { return nil }
        let id = FileItem.ID(([root.rawValue] + path).joined(separator: "/"))
        let isThere = (try? await fileSystem.item(at: id))?.acceptsItems ?? false
        guard isThere || FilingTemplateRule.has(path, of: year, in: templates) else { return nil }
        return FilingDestination(
            root: root, path: path, isNew: !isThere, year: year, share: place.share,
            documents: place.documents, documentsOfSender: place.documentsOfSender)
    }
}
