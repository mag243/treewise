import Foundation
import TreewiseCore

/// The rows of the review: those that show, and those behind the line under the list.
extension NameReviewModel {
    /// The rows that show.
    public var rows: [NameProposalSession.Entry] {
        (session?.entries ?? []).filter { plans[$0.id]?.isHidden != true || $0.edit != nil }
    }

    /// The rows behind the line under the list.
    public var hiddenRows: [NameProposalSession.Entry] {
        (session?.entries ?? []).filter { plans[$0.id]?.isHidden == true && $0.edit == nil }
    }
}
