import AppKit
import TreewiseCore
import TreewiseUI

/// Measures the rows of the overview's list: the height a row needs at a width, and where
/// its parts go, from one calculation that the list and the row share.
@MainActor
final class NameReviewRowSizer {
    private let model: NameReviewModel
    private let measure = NameRowTextMeasure()
    /// A side to measure with, made as a row's own.
    private let side = NameReviewRowSide.makeStack()
    /// The size of each side measured.
    private var sideSizes: [NameReviewRowSide: NSSize] = [:]

    init(model: NameReviewModel) {
        self.model = model
    }

    /// Where the parts of the row of `id` go, and how high it is, at `width`.
    func layout(of content: NameReviewRowContent, id: FileItem.ID, width: CGFloat)
        -> NameReviewRowLayout
    {
        let side = sideSize(content.side, id: id)
        let namesWidth = NameReviewRowLayout.namesWidth(in: width, sideWidth: side.width)
        return NameReviewRowLayout(
            width: width, side: side,
            names: content.texts.map { measure.height(of: $0.text, $0.style, width: namesWidth) })
    }

    /// The size of a side like `shape`, measured once.
    func sideSize(_ shape: NameReviewRowSide, id: FileItem.ID) -> NSSize {
        if let size = sideSizes[shape] { return size }
        side.setViews(shape.views(id: id, model: model), in: .leading)
        let fitting = side.fittingSize
        let size = NSSize(width: ceil(fitting.width), height: ceil(fitting.height))
        side.setViews([], in: .leading)
        sideSizes[shape] = size
        return size
    }
}
