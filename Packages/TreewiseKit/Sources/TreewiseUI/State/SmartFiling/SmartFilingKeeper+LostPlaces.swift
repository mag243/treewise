import Foundation
import TreewiseCore

/// Proposals whose folder went, as one removed, renamed or moved: they are asked again at
/// once, not when the folder learned from is read again (owner, 2026-12-21).
extension SmartFilingKeeper {
    /// The most answers kept for the files the user asked about: those the bars show.
    static let answersKept = 50

    /// Lets go of what was told of these files, which no bar shows any more.
    public func forgetAnswers(for ids: [FileItem.ID]) {
        for id in ids { answers[id] = nil }
    }

    /// Looks whether a folder a proposal or an answer names is gone, after a change below a
    /// folder learned from.
    func checkPlaces() {
        guard checking == nil else {
            checksAgain = true
            return
        }
        // The answers are what the user looks at, or will.
        checking = Task(priority: .userInitiated) { [weak self] in
            repeat {
                self?.checksAgain = false
                await self?.checkPlacesOnce()
            } while !Task.isCancelled && self?.checksAgain == true
            if !Task.isCancelled { self?.checking = nil }
        }
    }

    /// Asks again what the user was told, after a folder learned from was read again: one
    /// renamed below it is known by its new name now.
    func askAgain() {
        guard !answers.isEmpty else { return }
        isAskingAll = true
        checkPlaces()
    }

    private func checkPlacesOnce() async {
        defer { placeChecks += 1 }
        let all = isAskingAll
        isAskingAll = false
        for proposal in proposals.values where await hasLostPlace(proposal) {
            look()
            break
        }
        for (id, answer) in answers {
            guard !Task.isCancelled else { return }
            let isLost = await hasLostPlace(answer)
            guard all || isLost else { continue }
            answers[id] = try? await advice(for: answer.item)
        }
    }

    /// Whether a folder the proposal names as there is not.
    private func hasLostPlace(_ proposal: SmartFilingProposal) async -> Bool {
        for destination in proposal.destinations where !destination.isNew {
            let item = try? await dependencies.fileSystem.item(at: destination.folder)
            if item?.acceptsItems != true { return true }
        }
        return false
    }
}
