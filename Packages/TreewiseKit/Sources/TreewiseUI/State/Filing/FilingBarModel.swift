import Foundation
import Observation
import TreewiseCore
import TreewiseFileSystem

/// The bar above the list that says where the selected files belong (ADR 0185, ADR 0188):
/// by itself for a file with a proposal that is ready, and for any file once the user asks.
@MainActor
@Observable
public final class FilingBarModel {
    /// What the bar says.
    public enum Shown {
        /// The files the user asked about are being read.
        case reading(count: Int)
        /// One file, with its folder, its three folders, or none.
        case one(FilingReviewModel.Entry)
        /// One file that already is where it belongs.
        case inPlace(FilingReviewModel.Entry)
        /// Several files.
        case several
        /// The add-on gave no answer.
        case failed(FilingProblem)
    }

    /// What the bar says, or nil while it does not show.
    public private(set) var shown: Shown?
    /// The files the bar is about, with their folders and names.
    public private(set) var review: FilingReviewModel?

    @ObservationIgnored private let keeper: FilingKeeper
    @ObservationIgnored private let nameThere: FilingReviewModel.NameThere
    @ObservationIgnored private var selection: [FileItem] = []
    /// The proposals the bar shows now, so the same ones are not named again.
    @ObservationIgnored private var proposals: [FilingProposal] = []
    /// The files the user asked about, for as long as they are selected.
    @ObservationIgnored private var isAsked = false
    @ObservationIgnored private var working: Task<Void, Never>?

    /// Creates a bar on the proposals of `keeper`.
    public init(keeper: FilingKeeper, nameThere: @escaping FilingReviewModel.NameThere) {
        self.keeper = keeper
        self.nameThere = nameThere
    }

    /// Whether the user can ask where these items belong: files, with Smart Filing at work.
    public func canAsk(about items: [FileItem]) -> Bool {
        keeper.isWorking && !items.isEmpty
            && items.allSatisfy {
                $0.kind == .file && $0.isMovable && !$0.id.isInsideArchive
            }
    }

    /// Follows the selection, and the proposals that became ready for it.
    public func follow(_ items: [FileItem]) {
        if items != selection {
            selection = items
            isAsked = false
        }
        guard !isAsked else { return }
        guard canAsk(about: items) else { return hide() }
        let ready = items.compactMap { keeper.proposals[$0.id] }
        guard !ready.isEmpty else { return hide() }
        // Files selected along with one that has a proposal show as not known.
        show(
            items.map { item in
                keeper.proposals[item.id]
                    ?? FilingProposal(
                        item: item, sureness: .ofNone, destinations: [], sender: nil)
            })
    }

    /// Finds out where the selected files belong, as the user asked.
    public func ask(about items: [FileItem]) {
        guard canAsk(about: items) else { return }
        selection = items
        isAsked = true
        proposals = []
        review = nil
        shown = .reading(count: items.count)
        working?.cancel()
        working = Task { [keeper] in
            do {
                var found: [FilingProposal] = []
                for item in items { found.append(try await keeper.proposal(for: item)) }
                guard !Task.isCancelled else { return }
                await name(found)
            } catch let problem as FilingProblem {
                guard !Task.isCancelled else { return }
                shown = .failed(problem)
            } catch {
                return
            }
        }
    }

    /// Closes the bar for these files. One with a proposal that was ready gets none again
    /// (ADR 0186).
    public func dismiss() async {
        let items = selection.filter { keeper.proposals[$0.id] != nil }
        hide()
        for item in items { await keeper.dismiss(item) }
    }

    /// Sends the one file in the bar to another folder.
    public func choose(_ destination: FilingDestination) async {
        guard let review, let entry = review.entries.first, review.entries.count == 1 else {
            return
        }
        await review.choose(destination, for: [entry.id])
        showReview()
    }

    /// Has the one file in the bar keep its name.
    public func keepName() {
        guard let review, let entry = review.entries.first else { return }
        review.keepName(of: entry.id)
        showReview()
    }

    /// Waits until the bar shows what it found.
    public func settle() async { await working?.value }

    private func show(_ found: [FilingProposal]) {
        guard found != proposals else { return }
        proposals = found
        working?.cancel()
        // The bar of the files selected before must not stand above these.
        if review?.entries.map(\.id) != found.map(\.item.id) { shown = nil }
        working = Task { await name(found) }
    }

    /// Shows the proposals once the files have their names, so the bar does not change
    /// under the pointer.
    private func name(_ found: [FilingProposal]) async {
        let review = FilingReviewModel(found, nameThere: nameThere)
        await review.start()
        guard !Task.isCancelled else { return }
        proposals = found
        self.review = review
        showReview()
    }

    private func showReview() {
        guard let review, let first = review.entries.first else { return }
        if review.entries.count > 1 {
            shown = .several
        } else if first.proposal.isInPlace, first.destination == nil {
            shown = .inPlace(first)
        } else {
            shown = .one(first)
        }
    }

    private func hide() {
        working?.cancel()
        working = nil
        (shown, review, proposals, isAsked) = (nil, nil, [], false)
    }
}
