import Foundation
import Observation
import TreewiseCore

/// The sheet where the user points at a folder to learn from, or changes what of it is read
/// (ADR 0186, ADR 0187): the folders below it to tick, the names to leave out and the years.
@MainActor
@Observable
public final class SmartFilingSourceModel {
    /// The choices of years; nil reads them all.
    public static let yearChoices: [Int?] = [2, 3, 5, 10, nil]

    /// The folder pointed at.
    public let folder: FileItem.ID
    /// Whether Treewise does not learn from it yet.
    public let isNew: Bool
    /// The folders inside it Treewise learns from, which it takes the place of.
    public let replacing: [String]
    /// What the user chose so far.
    public private(set) var source: SmartFilingSource
    /// What that selects; nil until the folders below were found.
    public private(set) var selection: SmartFilingSelection?
    /// Whether the folder could not be read.
    public private(set) var isUnreadable = false

    @ObservationIgnored private var tree: SmartFilingTree?

    /// Creates the sheet's model; `load(from:)` finds the folders.
    public init(
        folder: FileItem.ID, source: SmartFilingSource, isNew: Bool, replacing: [String] = []
    ) {
        self.folder = folder
        self.source = source
        self.isNew = isNew
        self.replacing = replacing
    }

    /// Finds the folders below.
    public func load(from keeper: SmartFilingKeeper) async {
        do {
            tree = try await keeper.tree(of: folder)
            select()
        } catch is CancellationError {
            return
        } catch {
            isUnreadable = true
        }
    }

    /// How many documents are read: those selected that are on this Mac.
    public var documents: Int {
        guard let tree, let selection else { return 0 }
        return selection.files.count { !tree.onlyOnline.contains($0.key) }
    }

    /// How many are selected but only in the cloud, which Treewise does not download.
    public var onlyOnline: Int { (selection?.files.count ?? 0) - documents }

    /// Whether there is something to learn from.
    public var canLearn: Bool { documents > 0 }

    /// Ticks or unticks a folder, in every year.
    public func setReads(_ folder: [String], _ reads: Bool) {
        source.setReads(folder, reads)
        select()
    }

    /// Reads another number of years, all for nil.
    public func setYears(_ years: Int?) {
        source.years = years
        select()
    }

    /// The names of folders left out wherever they are, as the user types them, with a comma
    /// between two.
    public var leftOutNames: String {
        get { source.leftOutNames.joined(separator: ", ") }
        set {
            source.leftOutNames = newValue.split(separator: ",")
                .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            select()
        }
    }

    private func select() {
        selection = tree.map { SmartFilingSelection(of: $0, by: source) }
    }
}
