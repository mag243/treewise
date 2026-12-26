import Foundation

extension NameProposalSession {
    /// One item under review. `Invariant:` `proposals` follows the order of the
    /// modules and each module's ranking, holds no two names the file system treats
    /// as the same, and holds only names that passed `ProposedName`.
    public struct Entry: Identifiable, Hashable, Sendable {
        /// Where an item stands in the review.
        public enum State: Hashable, Sendable {
            /// Not decided yet.
            case pending
            /// To be renamed to the current name.
            case approved
            /// To be left as it is.
            case skipped
        }

        /// A valid name among the options of an item.
        public struct Option: Hashable, Sendable {
            /// The full name, with its extension.
            public internal(set) var name: String
            /// The modules that proposed it, in their order.
            public internal(set) var moduleIDs: [String]
            /// Where its date comes from, or nil when it has no suggested date.
            public internal(set) var dateSource: NameProposal.DateSource?
            /// The keys of the fields it leaves open (ADR 0159).
            public internal(set) var gaps: [String] = []
            /// The rule that made it, when it repairs the item's name (ADR 0170).
            public internal(set) var repair: NameProposal.Repair?
            /// What is to be known of the period in it (ADR 0207).
            public internal(set) var periodNote: NameTemplate.PeriodNote?
        }

        /// Which of the options is current.
        enum Selection: Hashable, Sendable {
            case none
            /// The name the item has, the first option of a name that fits (ADR 0138).
            case original
            case proposal(key: String)
            case edit
        }

        /// Where the current name stands among the options, for "2 of 3".
        public struct Position: Hashable, Sendable {
            /// The current option's index, from 0.
            public let index: Int
            /// How many options there are.
            public let count: Int

            /// Creates a position.
            public init(index: Int, count: Int) {
                self.index = index
                self.count = count
            }
        }

        /// The item.
        public let id: FileItem.ID
        /// The folder that holds the item.
        public let folder: FileItem.ID
        /// The name the item has now.
        public let originalName: String
        /// The item's kind, which decides whether it has an extension.
        public let kind: ItemKind
        /// The proposals so far, in order.
        public internal(set) var proposals: [Option] = []
        /// What the user typed, if anything. It stays an option while stepping.
        public internal(set) var edit: String?
        /// Where the item stands in the review.
        public internal(set) var state = State.pending
        /// The modules whose templates the current name fits, in their order.
        public internal(set) var fittingModuleIDs: [String] = []
        /// Whether no module that is on handles this item, which then stays as it is.
        public internal(set) var isOutOfScope = false
        var selection = Selection.none
        /// Whether the user stepped to the current option. Until then a row that waits
        /// shows the best option, whichever module answered first (ADR 0073).
        var isSteppedTo = false

        /// Creates an entry without proposals.
        public init(id: FileItem.ID, folder: FileItem.ID, originalName: String, kind: ItemKind) {
            self.id = id
            self.folder = folder
            self.originalName = originalName
            self.kind = kind
        }

        /// Whether the user approved, skipped, edited or stepped through this row, so that
        /// a late answer, as a sender read from a logo, leaves it as the user left it
        /// (ADR 0163).
        public var isTouchedByUser: Bool {
            state != .pending || edit != nil || isSteppedTo
        }

        /// The name currently chosen, or nil before there is one.
        public var currentName: String? {
            switch selection {
            case .none, .original: nil
            case .edit: edit
            case .proposal(let key): proposals.first { Self.key($0.name) == key }?.name
            }
        }

        /// The name an edit starts from: the current one, or the name the item has while it
        /// rests fitting (ADR 0138); nil when there is none yet.
        public var nameToEdit: String? {
            currentName ?? (restsFitting ? ProposedName.shownName(fromDisk: originalName) : nil)
        }

        /// Whether the item fits a template and keeps its own name, so it needs no
        /// decision. Its proposals stay options to step to (ADR 0138).
        public var restsFitting: Bool {
            fits && edit == nil && (selection == .original || selection == .none)
        }

        /// Whether the name fits a template, which makes it the first option.
        var fits: Bool { !fittingModuleIDs.isEmpty }

        /// The proposal currently chosen, or nil when another option is.
        public var currentProposal: Option? {
            guard case .proposal(let key) = selection else { return nil }
            return proposals.first { Self.key($0.name) == key }
        }

        /// Why the current name cannot be approved, or nil when it can.
        public var problem: ProposedNameProblem? {
            guard !isOutOfScope, let name = currentName else { return .noName }
            if name == ProposedName.shownName(fromDisk: originalName) { return .unchanged }
            if name.contains(NameTemplate.gap) { return .hasGap }
            return ProposedName.problem(inEdit: name)
        }

        /// Where the current name's date comes from, or nil when it has no suggested date.
        public var currentDateSource: NameProposal.DateSource? {
            currentProposal?.dateSource
        }

        /// What is to be known of the period in the current name, or nil for nothing.
        public var currentPeriodNote: NameTemplate.PeriodNote? {
            currentProposal?.periodNote
        }

        /// The keys of the fields the current name leaves open, for the overview to say why;
        /// none for a name the user typed (ADR 0159).
        public var currentGaps: [String] {
            currentProposal?.gaps ?? []
        }

        /// The rule that made the current option, when it repairs the item's name; nil for a
        /// new name and for a name the user typed (ADR 0170).
        public var currentRepair: NameProposal.Repair? {
            currentProposal?.repair
        }

        /// The personal data in the chosen proposal (ADR 0060). A name the user typed is
        /// left alone, because the user wrote it on purpose.
        public var personalData: [PersonalData] {
            guard case .proposal = selection, let name = currentName else { return [] }
            return PersonalData.found(in: name)
        }

        /// The current name's place among the options, or nil before there is one.
        public var position: Position? {
            guard let index = selectedIndex else { return nil }
            return Position(index: index, count: optionCount)
        }

        /// The options in order: the name the item has when it fits, the proposals, and
        /// the user's edit.
        private var options: [Selection] {
            (fits ? [.original] : []) + proposals.map { .proposal(key: Self.key($0.name)) }
                + (edit == nil ? [] : [.edit])
        }

        private var optionCount: Int { options.count }

        private var selectedIndex: Int? {
            selection == .none ? nil : options.firstIndex(of: selection)
        }

        /// Moves to the next or previous option, wrapping around.
        mutating func step(by direction: StepDirection) {
            guard let index = selectedIndex, optionCount > 0 else { return }
            selection = options[(index + direction.offset + optionCount) % optionCount]
            state = .pending
            isSteppedTo = true
        }

        /// The form two names share when the file system treats them as the same.
        static func key(_ name: String) -> String {
            ConflictResolver.comparisonKey(name)
        }
    }
}
