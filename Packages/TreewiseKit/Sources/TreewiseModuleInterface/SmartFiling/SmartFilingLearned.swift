/// What an add-on learned from a lesson.
public struct SmartFilingLearned: Hashable, Sendable, Codable {
    /// What to keep and to give back with the next lesson and each question.
    public let memory: SmartFilingMemory
    /// How it went, nil while another lesson follows.
    public let report: SmartFilingReport?

    /// Creates an answer.
    public init(memory: SmartFilingMemory, report: SmartFilingReport?) {
        self.memory = memory
        self.report = report
    }
}
