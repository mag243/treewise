/// A name made for an item from a module's values (ADR 0057). The values come from
/// a module and are not trusted: `ProposedName` checks the name before it can reach
/// a file.
public struct NameProposal: Hashable, Sendable {
    /// Where a date in the name comes from, when it comes from the file and not from a
    /// document's contents. Such a date is a suggestion for the user to look at.
    public enum DateSource: String, Hashable, Sendable, Codable {
        /// Inside the file: a PDF's creation date or a photo's capture date.
        case insideFile
        /// The file system's dates of the file.
        case fileSystem
    }

    /// The rule that made a proposal which repairs the name a file has, keeping its words
    /// (ADR 0170).
    public enum Repair: String, Hashable, Sendable, Codable {
        /// Stray spaces removed (ADR 0057).
        case spaces
        /// Fixed text or the folder's name written as the pattern writes it (ADR 0067).
        case fixedText
        /// The separator after a field written as the pattern writes it (ADR 0169).
        case separator
        /// The sender spelled as its document spells it (ADR 0169).
        case spelling
        /// The kind of document written as the pattern writes it (ADR 0171).
        case kind
    }

    /// The id of a proposal from Treewise itself, like repairing stray spaces.
    public static let treewiseID = "treewise"

    /// The name, with or without the item's extension.
    public let name: String
    /// The module whose values made it.
    public let moduleID: String
    /// Where its date comes from, or nil when it has no such date.
    public let dateSource: DateSource?
    /// The keys of the fields it leaves open, as `sender` or `date:content` (ADR 0159).
    public let gaps: [String]
    /// The rule that made it, when it repairs the name the file has; nil for a new name.
    public let repair: Repair?
    /// What is to be known of the period in the name; nil for nothing (ADR 0207).
    public let periodNote: NameTemplate.PeriodNote?

    /// Creates a proposal.
    public init(
        name: String, moduleID: String, dateSource: DateSource? = nil, gaps: [String] = [],
        repair: Repair? = nil, periodNote: NameTemplate.PeriodNote? = nil
    ) {
        self.name = name
        self.moduleID = moduleID
        self.dateSource = dateSource
        self.gaps = gaps
        self.repair = repair
        self.periodNote = periodNote
    }

    /// Makes the proposals for a module's ranked sets of values, in their order, each with
    /// a name per part of a choice of parts (ADR 0064). A set without any value gives none.
    /// Treewise supplies the folder's name and the next period itself, so a module never
    /// sees them. A date equal to `suggestedDate`, or a year taken from it, keeps that
    /// date's source.
    ///
    /// - Parameters:
    ///   - foldersAbove: The names of the folders above the item's folder, nearest first,
    ///     for `{folder:2}` and higher (ADR 0089).
    ///   - folderNames: The names in the folder, split once for all its files, for the
    ///     series; the item's own name among them is left out.
    ///   - namesYearBefore: The names in the same folder a year before, from which a period
    ///     with `next` goes on when the folder has none (ADR 0207).
    ///   - currentName: The item's name, which puts the part it fits first. When it nearly
    ///     fits, it comes first itself, with the template's fixed text and the folder's name
    ///     written right, or the separator after a field where the values show its end.
    public static func make(
        from valueSets: [[String: NameTemplate.Value]], template: NameTemplate, moduleID: String,
        folderName: String, foldersAbove: [String] = [], suggestedDate: SuggestedDate?,
        folderNames: FolderNames = FolderNames([]),
        namesYearBefore: FolderNames = FolderNames([]), currentName: String = ""
    ) -> [NameProposal] {
        let folders = NameTemplate.folderValues([folderName] + foldersAbove)
        let context = NameTemplate.Context(
            siblingNames: folderNames.stems(besides: currentName),
            currentName: ProposedName.stem(of: currentName), fileYear: suggestedDate?.year,
            date: suggestedDate,
            folder: NameTemplate.FolderYear(
                folders: [folderName] + foldersAbove, namesYearBefore: namesYearBefore.stems))
        // A name that nearly fits comes first, written right (ADR 0067).
        let corrected =
            template.correctedName(context.currentName, fixed: folders).map {
                NameProposal(name: $0, moduleID: moduleID, repair: .fixedText)
            }
            ?? template.separatorWrittenRight(
                context.currentName, fixed: folders, values: valueSets
            ).map { NameProposal(name: $0, moduleID: moduleID, repair: .separator) }
        let made = valueSets.flatMap { values in
            // Treewise names the folders; a module cannot.
            var all = values
            for (key, name) in folders { all[key] = .text(name) }
            let usesDate = suggestedDate.map { template.uses(date: $0.value, in: all) } ?? false
            return template.names(from: all, context: context).map { made in
                NameProposal(
                    name: made.name, moduleID: moduleID,
                    dateSource: usesDate || made.usesFileYear ? suggestedDate?.source : nil,
                    gaps: made.gaps, periodNote: made.periodNote)
            }
        }
        guard let corrected else { return made }
        return [corrected] + made.filter { $0.name != corrected.name }
    }
}
