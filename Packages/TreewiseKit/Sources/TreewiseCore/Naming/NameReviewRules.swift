/// What a review of names looks at and what it reads (ADR 0057). Templates are judged
/// here, without a module and without reading a file, so a whole folder reads only
/// what does not fit yet.
public enum NameReviewRules {
    /// What the user opened the review for.
    public enum Scope: Hashable, Sendable {
        /// The files directly in a folder.
        case wholeFolder
        /// Items the user selected.
        case selection
    }

    /// A module that is on, with its template for this folder.
    public struct Module: Hashable, Sendable {
        /// The module's id.
        public let id: String
        /// Its template for this folder.
        public let template: NameTemplate

        /// Creates a module.
        public init(id: String, template: NameTemplate) {
            self.id = id
            self.template = template
        }
    }

    /// What happens to one item in a review.
    public struct Plan: Hashable, Sendable {
        /// The modules whose templates the name fits.
        public let fittingModules: [String]
        /// The modules to ask for values, which reads the item if they need contents.
        public let modulesToAsk: [String]
        /// Whether no module that is on handles the item.
        public let isOutOfScope: Bool
        /// Whether it stays behind the line under the table.
        public let isHidden: Bool
        /// Whether the user chose to always skip it in a whole-folder review.
        public let isAlwaysSkipped: Bool
        /// The same name with its kind of document written as the pattern writes it (ADR
        /// 0171), or its stray spaces repaired, if the rest of it fits, or, for a name that
        /// fits, spelled as its document spells its sender (ADR 0169).
        public let repair: NameProposal?
        /// Whether `repair` spells the name as its document does.
        public let repairsSpelling: Bool
        /// Whether `repair` may be wrong, so Approve All leaves it out: a sender's spelling,
        /// which a misread document may give, or a kind read from a word that only nearly
        /// names it (ADR 0171).
        public let needsOwnApproval: Bool
    }

    /// The item under review.
    public struct Item: Hashable, Sendable {
        /// Its name on disk.
        public let name: String
        /// Its kind.
        public let kind: ItemKind
        /// The ids of the modules that handle its type.
        public let handledBy: [String]

        /// Creates an item.
        public init(name: String, kind: ItemKind, handledBy: [String]) {
            self.name = name
            self.kind = kind
            self.handledBy = handledBy
        }
    }

    /// The folder that holds the item.
    public struct Folder: Hashable, Sendable {
        /// Its name.
        public let name: String
        /// The names of the folders above it, nearest first, for `{folder:2}` and higher
        /// (ADR 0089).
        public let foldersAbove: [String]
        /// The names the user always skips in it, on disk.
        public let alwaysSkipped: Set<String>
        /// The spelling repairs the user skipped, by `SpellingRepair.declineKey`.
        public let declinedRepairs: Set<String>
        /// The right spelling of each sender the folder knows (ADR 0171); when it knows
        /// none, the item's own document's sender is the one it knows.
        public let senderSpellings: SenderSpellings
        /// The parts the folder's names give the sender, which say which short form of a
        /// sender it uses (ADR 0171).
        public let senderForms: [String]

        /// Creates a folder.
        public init(
            name: String, alwaysSkipped: Set<String>, foldersAbove: [String] = [],
            declinedRepairs: Set<String> = [], senderSpellings: SenderSpellings = .init(),
            senderForms: [String] = []
        ) {
            self.name = name
            self.foldersAbove = foldersAbove
            self.alwaysSkipped = alwaysSkipped
            self.declinedRepairs = declinedRepairs
            self.senderSpellings = senderSpellings
            self.senderForms = senderForms
        }
    }

    /// Decides what happens to an item, or nil when a whole-folder review leaves it out.
    /// `modules` are those that are on, in their order; `found` holds, by module, what the
    /// item's contents gave, where they were read.
    public static func plan(
        for item: Item, in folder: Folder, scope: Scope, modules: [Module],
        found: [String: [String: NameTemplate.Value]] = [:]
    ) -> Plan? {
        let (name, kind) = (item.name, item.kind)
        // Suggest Names names files: a folder is left out of a selection too (ADR 0137).
        if kind.isContainer { return nil }
        let shown = ProposedName.shownName(fromDisk: name)
        let handling = modules.filter { item.handledBy.contains($0.id) }
        let fixed = NameTemplate.folderValues([folder.name] + folder.foldersAbove)
        let fits = { (candidate: String, module: Module) in
            module.template.matches(FileName.split(candidate, kind: kind).0, fixed: fixed)
        }
        let fitting = handling.filter { fits(shown, $0) }.map(\.id)
        let spacesRepaired = ProposedName.repairingSpaces(in: shown)
        let kindWritten = kindRepair(
            of: spacesRepaired ?? shown, shown: shown, kind: kind, modules: handling,
            folder: folder)
        let spaces = spacesRepaired.flatMap { repaired in
            handling.contains { fits(repaired, $0) } ? repaired : nil
        }
        let spelling =
            spaces == nil && kindWritten == nil
            ? spellingRepair(
                of: item, in: folder, modules: handling.filter { fitting.contains($0.id) },
                found: found) : nil
        let repair =
            proposal(kindWritten?.name, .kind) ?? proposal(spaces, .spaces)
            ?? proposal(spelling, .spelling)
        let skipped = scope == .wholeFolder && folder.alwaysSkipped.contains(name)
        let hidden =
            scope == .wholeFolder
            && (skipped || (!fitting.isEmpty && spelling == nil && kindWritten == nil))
        let waits = hidden || (scope == .wholeFolder && repair != nil)
        return Plan(
            fittingModules: fitting, modulesToAsk: waits ? [] : handling.map(\.id),
            isOutOfScope: handling.isEmpty, isHidden: hidden, isAlwaysSkipped: skipped,
            repair: repair, repairsSpelling: spelling != nil,
            needsOwnApproval: spelling != nil || kindWritten?.exact == false)
    }

    /// Treewise's proposal of a repaired name.
    private static func proposal(_ name: String?, _ repair: NameProposal.Repair) -> NameProposal? {
        name.map { NameProposal(name: $0, moduleID: NameProposal.treewiseID, repair: repair) }
    }

    /// `name` with its kind of document written as the first of `modules` whose pattern
    /// it then fits writes it, from the word in the name alone, and whether that word names
    /// the kind exactly; nil too where the user skipped that repair of `shown` (ADR 0171).
    private static func kindRepair(
        of name: String, shown: String, kind: ItemKind, modules: [Module], folder: Folder
    ) -> (name: String, exact: Bool)? {
        let fixed = NameTemplate.folderValues([folder.name] + folder.foldersAbove)
        let (stem, pathExtension) = FileName.split(name, kind: kind)
        for module in modules {
            guard let written = module.template.kindWrittenRight(stem, fixed: fixed) else {
                continue
            }
            let repaired = written + pathExtension
            let key = SpellingRepair.declineKey(name: shown, repaired: repaired)
            guard !folder.declinedRepairs.contains(key) else { return nil }
            let word = module.template.kindWord(in: stem, fixed: fixed)
            return (repaired, word.flatMap(DocumentKind.named(exactly:)) != nil)
        }
        return nil
    }

    /// A fitting name with its sender spelled right, by the first of its fitting `modules`
    /// whose pattern it then fits, unless the user skipped that repair (ADR 0169, ADR
    /// 0171).
    private static func spellingRepair(
        of item: Item, in folder: Folder, modules: [Module],
        found: [String: [String: NameTemplate.Value]]
    ) -> String? {
        let shown = ProposedName.shownName(fromDisk: item.name)
        let fixed = NameTemplate.folderValues([folder.name] + folder.foldersAbove)
        for module in modules {
            var spellings = folder.senderSpellings
            if spellings.isEmpty, case .text(let sender) = found[module.id]?["sender"] {
                spellings = SenderSpellings(documents: [sender])
            }
            guard !spellings.isEmpty,
                let repaired = SpellingRepair.repairing(
                    shown, kind: item.kind, template: module.template, fixed: fixed,
                    spellings: spellings, forms: folder.senderForms),
                !folder.declinedRepairs.contains(
                    SpellingRepair.declineKey(name: shown, repaired: repaired))
            else { continue }
            return repaired
        }
        return nil
    }
}
