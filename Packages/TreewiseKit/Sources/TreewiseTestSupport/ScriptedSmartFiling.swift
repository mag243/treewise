import Synchronization
import TreewiseModuleInterface

/// What a scripted host answers as an add-on for filing, and what it was asked (ADR 0189).
/// Without a script it answers nothing, as an add-on without a licence.
public final class ScriptedSmartFiling: Sendable {
    private struct State {
        var record: @Sendable (ContentRequest) -> SmartFilingRecord? = { _ in nil }
        var learned: @Sendable (SmartFilingLesson) -> SmartFilingLearned? = { _ in nil }
        var advice: @Sendable (SmartFilingQuestion) -> SmartFilingAdvice? = { _ in nil }
        var requests: [ContentRequest] = []
        var lessons: [SmartFilingLesson] = []
        var questions: [SmartFilingQuestion] = []
        var lessonError: NameModuleHostError?
        var adviceError: @Sendable (SmartFilingQuestion) -> NameModuleHostError? = { _ in nil }
        var priorities: [TaskPriority] = []
    }

    private let state = Mutex(State())

    /// Scripts what documents say.
    public func setRecord(_ answer: @escaping @Sendable (ContentRequest) -> SmartFilingRecord?) {
        state.withLock { $0.record = answer }
    }

    /// Scripts what folders teach.
    public func setLearned(_ answer: @escaping @Sendable (SmartFilingLesson) -> SmartFilingLearned?)
    {
        state.withLock { $0.learned = answer }
    }

    /// Has every lesson fail with `error`, or none for nil.
    public func setLessonError(_ error: NameModuleHostError?) {
        state.withLock { $0.lessonError = error }
    }

    /// Scripts where documents belong.
    public func setAdvice(_ answer: @escaping @Sendable (SmartFilingQuestion) -> SmartFilingAdvice?)
    {
        state.withLock { $0.advice = answer }
    }

    /// Has the question about some documents fail.
    public func setAdviceError(
        _ error: @escaping @Sendable (SmartFilingQuestion) -> NameModuleHostError?
    ) {
        state.withLock { $0.adviceError = error }
    }

    /// The documents it was asked to read, in order.
    public var requests: [ContentRequest] { state.withLock { $0.requests } }
    /// The lessons it was given, in order.
    public var lessons: [SmartFilingLesson] { state.withLock { $0.lessons } }
    /// The documents it was asked the place of, in order.
    public var questions: [SmartFilingQuestion] { state.withLock { $0.questions } }
    /// The priorities it was asked at, read, lesson and question alike, in order.
    public var priorities: [TaskPriority] { state.withLock { $0.priorities } }

    /// Forgets the priorities asked at so far.
    public func clearPriorities() { state.withLock { $0.priorities = [] } }

    func record(for request: ContentRequest) -> SmartFilingRecord? {
        state.withLock { state -> @Sendable (ContentRequest) -> SmartFilingRecord? in
            state.requests.append(request)
            state.priorities.append(Task.currentPriority)
            return state.record
        }(request)
    }

    func learn(_ lesson: SmartFilingLesson) throws -> SmartFilingLearned? {
        let (answer, error) = state.withLock { state in
            state.lessons.append(lesson)
            state.priorities.append(Task.currentPriority)
            return (state.learned, state.lessonError)
        }
        if let error { throw error }
        return answer(lesson)
    }

    func advice(on question: SmartFilingQuestion) throws -> SmartFilingAdvice? {
        let (answer, error) = state.withLock { state in
            state.questions.append(question)
            state.priorities.append(Task.currentPriority)
            return (state.advice, state.adviceError)
        }
        if let error = error(question) { throw error }
        return answer(question)
    }
}

extension ScriptedModuleHost {
    /// Records the request and gives the scripted record.
    public func smartFilingRecord(moduleID: String, request: ContentRequest) async throws
        -> SmartFilingRecord?
    {
        smartFiling.record(for: request)
    }

    /// Records the lesson and gives what is scripted to be learned.
    public func smartFilingLearned(moduleID: String, lesson: SmartFilingLesson) async throws
        -> SmartFilingLearned?
    {
        try smartFiling.learn(lesson)
    }

    /// Records the question and gives the scripted advice.
    public func smartFilingAdvice(moduleID: String, question: SmartFilingQuestion) async throws
        -> SmartFilingAdvice?
    {
        try smartFiling.advice(on: question)
    }
}
