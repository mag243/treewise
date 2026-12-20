import Foundation
import TreewiseCore
import TreewiseFileSystem
import TreewiseModuleInterface

/// What Treewise says of where files belong, in the bar, the menus and the review (ADR 0186,
/// ADR 0188). Names in it are strong, so a file or a folder stands out from the sentence.
public enum SmartFilingText {
    /// Between two folders of a path.
    static let divider = " › "
    /// How many folders of a path the bar shows, the last ones.
    static let foldersShown = 2

    /// The command, in the menus, and the button that files.
    public static var file: String { String(localized: "File", bundle: .module) }
    /// Files that Treewise knows the folder of, or that can be filed now.
    public static var review: String { String(localized: "Review…", bundle: .module) }

    // MARK: - Folders

    /// The whole path of a folder, from the one pointed at down.
    public static func path(_ destination: SmartFilingDestination) -> String {
        destination.names.joined(separator: divider)
    }

    /// A folder as the bar shows it: its last two names, the start left out.
    public static func shortPath(_ destination: SmartFilingDestination) -> String {
        let names = destination.names
        guard names.count > foldersShown else { return names.joined(separator: divider) }
        return "…" + divider + names.suffix(foldersShown).joined(separator: divider)
    }

    /// Folders by their own names, with the folder above for those that share one.
    public static func briefNames(_ destinations: [SmartFilingDestination]) -> [String] {
        let own = destinations.map { $0.names.last ?? "" }
        return zip(destinations, own).map { destination, name in
            own.count(where: { $0 == name }) > 1
                ? destination.names.suffix(foldersShown).joined(separator: divider) : name
        }
    }

    /// Why a folder is proposed; nil for one the user chose.
    public static func reason(_ destination: SmartFilingDestination, sender: String?) -> String? {
        if let sender, destination.documentsOfSender > 0 {
            return String(
                localized: "\(destination.documentsOfSender) documents from \(sender) are there.",
                bundle: .module)
        }
        guard destination.documents > 0 else { return nil }
        return String(
            localized: "Reads like \(destination.documents) documents there.", bundle: .module)
    }

    // MARK: - The bar

    /// One file with its folder, and the name it gets there when that is another.
    public static func line(
        filing entry: SmartFilingReviewModel.Entry, in destination: SmartFilingDestination
    )
        -> AttributedString
    {
        let folder = StrongNames.mark(shortPath(destination))
        let name = entry.name
        let keeps = name == ProposedName.shownName(fromDisk: entry.item.name)
        let sentence =
            switch (destination.isNew, keeps) {
            case (false, false):
                String(localized: "File in \(folder) as \(name)", bundle: .module)
            case (false, true):
                String(localized: "File in \(folder)", bundle: .module)
            case (true, false):
                String(localized: "File in \(folder) (new folder) as \(name)", bundle: .module)
            case (true, true):
                String(localized: "File in \(folder) (new folder)", bundle: .module)
            }
        return StrongNames.text(sentence)
    }

    /// One file that belongs in one of a few folders, by their names.
    public static func line(oneOf destinations: [SmartFilingDestination], locale: Locale = .current)
        -> AttributedString
    {
        let names = briefNames(destinations).map(StrongNames.mark)
            .formatted(.list(type: .or).locale(locale))
        return StrongNames.text(String(localized: "Belongs in \(names)", bundle: .module))
    }

    /// The same where the names do not fit.
    public static func shortLine(oneOf destinations: [SmartFilingDestination]) -> AttributedString {
        AttributedString(
            localized: "Belongs in one of \(destinations.count) folders", bundle: .module)
    }

    /// One file Treewise does not know the folder of, or has only weak guesses for.
    public static func line(unsure proposal: SmartFilingProposal) -> AttributedString {
        let name = StrongNames.mark(ProposedName.shownName(fromDisk: proposal.item.name))
        return StrongNames.text(
            proposal.destinations.isEmpty
                ? String(
                    localized: "Treewise does not know where \(name) belongs.", bundle: .module)
                : String(
                    localized: "Treewise is not sure where \(name) belongs.", bundle: .module))
    }

    /// One file that already is in the folder it belongs in.
    public static func line(inPlace item: FileItem) -> AttributedString {
        let name = StrongNames.mark(ProposedName.shownName(fromDisk: item.name))
        return StrongNames.text(
            String(localized: "\(name) is where it belongs.", bundle: .module))
    }

    /// Several files: to one folder, or how many to how many folders.
    @MainActor
    public static func line(several review: SmartFilingReviewModel) -> AttributedString {
        let files = review.entries.count
        if let only = review.onlyFolder {
            let folder = StrongNames.mark(shortPath(only))
            return StrongNames.text(
                String(localized: "File \(files) files in \(folder)", bundle: .module))
        }
        if review.entries.allSatisfy(\.proposal.isInPlace) {
            return AttributedString(
                localized: "These \(files) files are where they belong.", bundle: .module)
        }
        let placed = review.entries.count { $0.destination != nil }
        // In one folder it is named, as "in 1 folders" reads badly and says less.
        if placed > 0, review.folders.count == 1 {
            let folder = StrongNames.mark(shortPath(review.folders[0]))
            return StrongNames.text(
                String(
                    localized: "File \(placed) of the \(files) selected files in \(folder)",
                    bundle: .module))
        }
        return placed > 0
            ? AttributedString(
                localized:
                    "File \(placed) of the \(files) selected files in \(review.folders.count) folders",
                bundle: .module)
            : AttributedString(
                localized: "Treewise is not sure where these \(files) files belong.",
                bundle: .module)
    }

    /// The line below several files: the folders, where the line above names none, and what
    /// has none yet.
    @MainActor
    public static func detail(several review: SmartFilingReviewModel) -> String {
        guard review.onlyFolder == nil else {
            return String(localized: "Each gets its name by the pattern there.", bundle: .module)
        }
        let open = review.entries.filter { $0.destination == nil && !$0.proposal.isInPlace }
        let several = open.count { !$0.proposal.several.isEmpty }
        let unknown = open.count - several
        var parts =
            review.folders.count < 2
            ? [] : [briefNames(review.folders).joined(separator: " · ")]
        if several > 0 {
            parts.append(
                String(localized: "\(several) belong in one of a few folders", bundle: .module))
        }
        if unknown > 0 {
            parts.append(
                String(
                    localized: "Treewise does not know where \(unknown) belong", bundle: .module))
        }
        return parts.joined(separator: " · ")
    }

    /// What the bar says while files are read.
    public static func reading(_ count: Int) -> String {
        String(localized: "Reading \(count) files…", bundle: .module)
    }

    /// Why there is no answer.
    public static func text(for problem: SmartFilingProblem) -> String {
        switch problem {
        case .mayNotWork:
            String(
                localized: "Smart Filing needs a licence, or its trial has ended.",
                bundle: .module)
        case .unreachable:
            String(localized: "Smart Filing did not answer. Try again later.", bundle: .module)
        case .folderUnreadable:
            String(localized: "The folder cannot be read.", bundle: .module)
        }
    }

    /// How many files of a folder can be filed, for the status bar.
    public static func ready(_ count: Int) -> String {
        String(localized: "\(count) can be filed", bundle: .module)
    }
}
