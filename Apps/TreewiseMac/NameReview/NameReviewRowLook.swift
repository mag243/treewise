import AppKit
import TreewiseCore
import TreewiseUI

/// Everything a row in the overview's list draws, as a value: a row view draws from it
/// alone, so a row whose look is the one it shows has nothing to do (ADR 0172).
struct NameReviewRowLook: Hashable {
    /// What stands before the row's icon.
    enum Approval: Hashable {
        /// Nothing: a file no add-on that is on handles.
        case none
        /// The mark of a name that already fits.
        case fits
        /// The checkbox that approves the name.
        case box(isOn: Bool)
    }

    /// What the name field shows beside the name, in the selected row.
    struct Field: Hashable {
        let placeholder: String
        /// The parts of the name its pattern's fields filled in.
        let marks: [NameFieldMark]
        /// Whether the arrow keys step through the row's options.
        let steps: Bool
    }

    /// The row's names and its side, which decide its height.
    let content: NameReviewRowContent
    let approval: Approval
    let isSkipped: Bool
    /// Whether the name already fits and rests, shown smaller.
    let restsFitting: Bool
    /// Whether another file has or gets the new name.
    let isConflicting: Bool
    /// Whether the name's date comes from the file, and needs a look.
    let dateFromFile: Bool
    let field: Field?
}

extension NameReviewRowLook {
    /// The look of the row of `entry` as the review has it now.
    @MainActor
    init(_ entry: NameProposalSession.Entry, isSelected: Bool, model: NameReviewModel) {
        content = NameReviewRowContent(entry, isSelected: isSelected, model: model)
        if entry.restsFitting {
            approval = .fits
        } else if entry.isOutOfScope {
            approval = .none
        } else {
            approval = .box(isOn: entry.state == .approved)
        }
        isSkipped = entry.state == .skipped
        restsFitting = entry.restsFitting
        isConflicting = model.conflicts[entry.id] != nil
        dateFromFile = entry.currentDateSource != nil
        if case .field = content.newName {
            field = Field(
                placeholder: NameReviewRowContent.emptyText(entry, model: model),
                marks: model.fieldMarks(of: entry.id),
                steps: (entry.position?.count ?? 0) > 1)
        } else {
            field = nil
        }
    }
}

/// What the look of a row that is not selected comes from: while it is the same, so is the
/// look. The selected row's look also follows the pattern and the folder's settings.
struct NameReviewRowInput: Hashable {
    let entry: NameProposalSession.Entry
    let isSelected: Bool
    let conflict: BatchRenameConflict.Kind?
    /// Whether the review still reads, which a row without a proposal says.
    let isReading: Bool
}
