import Foundation
import TreewiseCore
import TreewiseModuleInterface

/// A folder Treewise proposes for a file, as it is on disk (ADR 0189).
public struct SmartFilingDestination: Hashable, Sendable {
    /// The folder the user pointed at.
    public let root: FileItem.ID
    /// The folders from there down, in their year.
    public let path: [String]
    /// Whether the folder is missing and made when the file is filed, as a template has it.
    public let isNew: Bool
    /// The year of the folder, nil for one of no year.
    public let year: Int?
    /// How well it fits beside the other folders, from 0 to 1.
    public let share: Double
    /// How many documents are there, in every year.
    public let documents: Int
    /// How many of those are from the document's sender.
    public let documentsOfSender: Int
    /// Whether a folder template makes the folder, where it is new (ADR 0185).
    public var isMadeByTemplate = false
    /// The name settings the template gives the folder it makes, if any (ADR 0101, ADR 0189).
    public var nameSettings: FolderNameSettings?

    /// The folder's identity, whether it is there or not.
    public var folder: FileItem.ID { Self.folder(path, under: root) }

    /// The identity of the folder at `path` below `root`, whether it is there or not.
    public static func folder(_ path: some Collection<String>, under root: FileItem.ID)
        -> FileItem.ID
    {
        FileItem.ID(([root.rawValue] + path).joined(separator: "/"))
    }

    /// The names from the folder pointed at down, as the user reads them.
    public var names: [String] {
        ([(root.rawValue as NSString).lastPathComponent] + path)
            .map(ProposedName.shownName(fromDisk:))
    }
}

/// Where Treewise thinks a file belongs (ADR 0186).
public struct SmartFilingProposal: Hashable, Sendable {
    /// The file.
    public let item: FileItem
    /// How sure it is of the destinations.
    public let sureness: SmartFilingSureness
    /// The folders, the best first; empty when Treewise does not know.
    public let destinations: [SmartFilingDestination]
    /// Who sent the document, nil when it was not read.
    public let sender: String?

    /// That Treewise does not know where `item` belongs.
    static func unknown(_ item: FileItem) -> Self {
        SmartFilingProposal(item: item, sureness: .ofNone, destinations: [], sender: nil)
    }
    /// Whether the file already is in the folder proposed first.
    public var isInPlace: Bool {
        destinations.first.map { $0.folder == item.parentID } ?? false
    }

    /// The folder File files it in: only when Treewise is sure of one.
    public var only: SmartFilingDestination? { sureness == .ofOne ? destinations.first : nil }

    /// The folders it is one of, when Treewise is sure of that and not of one.
    public var several: [SmartFilingDestination] {
        sureness == .ofOneOfThree
            ? Array(destinations.prefix(SmartFilingSureness.severalPlaces)) : []
    }
}
