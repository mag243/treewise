import AppKit
import TreewiseCore
import TreewiseUI

/// What a row in the overview's list shows that decides its height: its names and its
/// side. The list keeps it for each row, to know which rows to measure again.
struct NameReviewRowContent: Hashable {
    /// What stands under the name a file has.
    enum NewName: Hashable {
        /// Nothing: a name that already fits shows once.
        case none
        /// The name proposed.
        case name(String)
        /// Words where no name is proposed.
        case empty(String)
        /// The name as text to edit, in the selected row.
        case field(String)
    }

    let original: String
    let newName: NewName
    let side: NameReviewRowSide

    /// The row's texts from the top down, each with what it is.
    var texts: [(text: String, style: NameRowTextMeasure.Style)] {
        switch newName {
        case .none: [(original, .original)]
        case .name(let name): [(original, .original), (name, .newName)]
        case .empty(let words): [(original, .original), (words, .empty)]
        case .field(let name): [(original, .original), (name, .field)]
        }
    }
}

extension NameReviewRowContent {
    /// What the row of `entry` shows as the review has it now.
    @MainActor
    init(_ entry: NameProposalSession.Entry, isSelected: Bool, model: NameReviewModel) {
        original = entry.originalName
        side = NameReviewRowSide(entry, isSelected: isSelected, model: model)
        if entry.restsFitting && !isSelected {
            newName = .none
        } else if isSelected, !entry.isOutOfScope {
            // A name that fits is edited from itself (ADR 0138).
            newName = .field(entry.nameToEdit ?? "")
        } else if let current = entry.currentName {
            newName = .name(current)
        } else {
            newName = .empty(Self.emptyText(entry, model: model))
        }
    }

    /// What stands where `entry` has no name proposed.
    @MainActor
    static func emptyText(_ entry: NameProposalSession.Entry, model: NameReviewModel) -> String {
        if entry.isOutOfScope { return String(localized: "Not for these add-ons. Stays as it is.") }
        return model.readingCount > 0
            ? String(localized: "Reading the file…")
            : String(localized: "No suggestion. Type a name.")
    }
}
