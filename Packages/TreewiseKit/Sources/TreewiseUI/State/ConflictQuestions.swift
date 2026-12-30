import Observation
import TreewiseCore

/// Asks the user what to do when a name is taken: Replace, Keep Both or Stop,
/// with "Apply to All" for the rest of the operation (PLAN.md §4.2, ADR 0047).
/// The iPad's folder view shows the question in a sheet. Two operations can ask at the same
/// time, as one that began before the locations changed goes on: the second waits its turn.
@MainActor
@Observable
public final class ConflictQuestions {
    public typealias Answer = AskingConflictResolver.Answer

    /// A name taken by an incoming item, waiting for its answer.
    public struct Question: Identifiable {
        public let id: Int
        public let name: String
        fileprivate let answer: CheckedContinuation<Answer, Never>
    }

    private var questions: [Question] = []
    private var asked = 0
    private var isClosed = false

    public init() {}

    /// The question the sheet shows, while an operation waits for its answer.
    public var question: Question? { questions.first }

    /// How many questions wait for the one shown.
    public var waitingCount: Int { max(questions.count - 1, 0) }

    /// A resolver for one operation, which remembers "Apply to All".
    public func resolver() -> some ConflictResolving {
        AskingConflictResolver { item in await self.ask(about: item) }
    }

    /// Answers the question shown; the next one shows.
    public func answer(_ decision: ConflictDecision, appliesToAll: Bool) {
        guard !questions.isEmpty else { return }
        questions.removeFirst().answer.resume(
            returning: Answer(decision: decision, appliesToAll: appliesToAll))
    }

    /// Answers Stop to every question, also to those asked from now on: the window that would
    /// show them is closed.
    public func close() {
        isClosed = true
        while !questions.isEmpty { answer(.stop, appliesToAll: true) }
    }

    private func ask(about item: FileItem) async -> Answer {
        guard !isClosed else { return Answer(decision: .stop, appliesToAll: true) }
        return await withCheckedContinuation { continuation in
            asked += 1
            questions.append(Question(id: asked, name: item.name, answer: continuation))
        }
    }
}
