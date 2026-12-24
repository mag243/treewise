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
            localized: "Looks like \(destination.documents) documents in that folder.",
            bundle: .module)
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

    /// The same where the names do not fit: what to do, the names being in the menu.
    public static func shortLine(oneOf destinations: [SmartFilingDestination]) -> AttributedString {
        AttributedString(localized: "Choose one of these folders", bundle: .module)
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

    /// Several files: what is filed, to one folder or to how many folders.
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
        guard placed(in: review) > 0 else {
            return AttributedString(
                localized: "Treewise is not sure where these \(files) files belong.",
                bundle: .module)
        }
        // In one folder it is named, as "in 1 folders" reads badly and says less.
        if review.folders.count == 1 {
            let folder = StrongNames.mark(shortPath(review.folders[0]))
            return StrongNames.text(String(localized: "File in \(folder)", bundle: .module))
        }
        return AttributedString(
            localized: "File in \(review.folders.count) folders", bundle: .module)
    }

    /// The line below several files: for how many of them the line above holds, where it is
    /// not all; the others are seen in the review.
    @MainActor
    public static func detail(several review: SmartFilingReviewModel) -> String {
        guard review.onlyFolder == nil else {
            return String(
                localized: "Each file is renamed to match the folder it goes to.", bundle: .module)
        }
        let files = review.entries.count
        let placed = placed(in: review)
        guard placed > 0, placed < files else { return "" }
        return String(localized: "for \(placed) of the \(files) files", bundle: .module)
    }

    @MainActor
    private static func placed(in review: SmartFilingReviewModel) -> Int {
        review.entries.count { $0.destination != nil }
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
        case .tooMuch:
            String(
                localized: "Treewise cannot keep more. Read fewer years, or leave a folder out.",
                bundle: .module)
        }
    }

    /// How many files of a folder can be filed, for the status bar.
    public static func ready(_ count: Int) -> String {
        String(localized: "\(count) files have a suggestion", bundle: .module)
    }
}
