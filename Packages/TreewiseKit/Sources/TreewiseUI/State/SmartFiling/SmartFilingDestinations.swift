import Foundation
import TreewiseCore
import TreewiseModuleInterface

/// Turns an add-on's advice into folders on disk (ADR 0189): a place whose folder is not there
/// is dropped, unless a folder template has it.
struct SmartFilingDestinations {
    let fileSystem: any FileSystemProviding
    /// The folders the user pointed at, by their ids.
    let roots: [String: FileItem.ID]
    let templates: [FolderTemplate]

    /// The years a folder can be of.
    private static let years = 1...9_999

    /// The proposal for `item`. One that lost a place it was sure of is sure of none: the
    /// folder it left out may have been the one.
    func proposal(for item: FileItem, by advice: SmartFilingAdvice) async -> SmartFilingProposal {
        var destinations: [SmartFilingDestination] = []
        var sureness = advice.sureness
        let decisive: Int =
            switch advice.sureness {
            case .ofOne: 1
            case .ofOneOfThree: SmartFilingSureness.severalPlaces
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
            let next = sureness == .ofOneOfThree ? SmartFilingSureness.severalPlaces : 1
            destinations.insert(destination, at: min(next, destinations.count))
        }
        return SmartFilingProposal(
            item: item, sureness: destinations.isEmpty ? .ofNone : sureness,
            destinations: destinations, sender: advice.sender)
    }

    /// Whether the folder at `path` below `root` is there.
    private func isFolder(_ path: some Collection<String>, in root: FileItem.ID) async -> Bool {
        let id = SmartFilingDestination.folder(path, under: root)
        return (try? await fileSystem.item(at: id))?.acceptsItems ?? false
    }

    /// Whether the folder at `path` is missing from its month, quarter or half on, the folder
    /// that one is in being there: the run of its siblings shows how it is written (ADR 0190).
    private func isNewPeriod(of place: SmartFilingPlace, at path: [String], in root: FileItem.ID)
        async -> Bool
    {
        guard let index = place.folders.firstIndex(where: SmartFilingPeriods.isPeriodMarked) else {
            return false
        }
        return await isFolder(path[..<index], in: root)
    }

    /// The place's folder in `year`, or nil when it is missing and no template has it, nor
    /// a run of months.
    private func destination(_ place: SmartFilingPlace, in year: Int?) async
        -> SmartFilingDestination?
    {
        // An add-on's answer comes from another process, so its numbers are checked.
        guard let root = roots[place.id], year.map(Self.years.contains) ?? true,
            place.month.map((1...SmartFilingPeriod.months).contains) ?? true
        else { return nil }
        let path = place.folders(in: year)
        guard !path.contains(where: SmartFilingPeriods.isMarked) else { return nil }
        let isThere = await isFolder(path, in: root)
        let made = isThere ? nil : SmartFilingTemplateRule.folder(path, of: year, in: templates)
        let mayBeMade = made != nil ? true : await isNewPeriod(of: place, at: path, in: root)
        guard isThere || mayBeMade else { return nil }
        return SmartFilingDestination(
            root: root, path: path, isNew: !isThere, year: year, share: place.share,
            documents: place.documents, documentsOfSender: place.documentsOfSender,
            isMadeByTemplate: made != nil, nameSettings: made?.names)
    }
}
