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

    /// Whether the folders below are still looked for, so there is nothing to show yet.
    public var isLooking: Bool { selection == nil && !isUnreadable }

    /// Finds the folders below and shows them as they are now.
    public func load(from keeper: SmartFilingKeeper) async {
        if await look(from: keeper) { await lookAgain(from: keeper) }
    }

    /// Shows the folders below as Treewise last read them, or else as they are on the disk;
    /// true for the first, which `lookAgain(from:)` brings up to date.
    public func look(from keeper: SmartFilingKeeper) async -> Bool {
        guard let known = keeper.knownTree(of: folder) else {
            await lookAgain(from: keeper)
            return false
        }
        await show(known)
        return true
    }

    /// Shows the folders below as they are on the disk now; what the user chose stays.
    public func lookAgain(from keeper: SmartFilingKeeper) async {
        do {
            let found = try await keeper.tree(of: folder)
            if found != tree { await show(found) }
        } catch is CancellationError {
            return
        } catch {
            isUnreadable = true
        }
    }

    /// Finding the years and months of a large tree takes long, so it is done away from the
    /// screen.
    private func show(_ found: SmartFilingTree) async {
        let asked = source
        let selected = await Task.detached { SmartFilingSelection(of: found, by: asked) }.value
        tree = found
        // The user may have chosen something meanwhile.
        if source == asked { selection = selected } else { select() }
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
