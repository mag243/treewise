/// What an add-on learned from a lesson.
public struct FilingLearned: Hashable, Sendable, Codable {
    /// What to keep and to give back with the next lesson and each question.
    public let memory: FilingMemory
    /// How it went, nil while another lesson follows.
    public let report: FilingReport?

    /// Creates an answer.
    public init(memory: FilingMemory, report: FilingReport?) {
        self.memory = memory
        self.report = report
    }
}
