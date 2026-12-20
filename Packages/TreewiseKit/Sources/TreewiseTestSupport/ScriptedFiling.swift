import Synchronization
import TreewiseModuleInterface

/// What a scripted host answers as an add-on for filing, and what it was asked (ADR 0189).
/// Without a script it answers nothing, as an add-on without a licence.
public final class ScriptedFiling: Sendable {
    private struct State {
        var record: @Sendable (ContentRequest) -> FilingRecord? = { _ in nil }
        var learned: @Sendable (FilingLesson) -> FilingLearned? = { _ in nil }
        var advice: @Sendable (FilingQuestion) -> FilingAdvice? = { _ in nil }
        var requests: [ContentRequest] = []
        var lessons: [FilingLesson] = []
        var questions: [FilingQuestion] = []
    }

    private let state = Mutex(State())

    /// Scripts what documents say.
    public func setRecord(_ answer: @escaping @Sendable (ContentRequest) -> FilingRecord?) {
        state.withLock { $0.record = answer }
    }

    /// Scripts what folders teach.
    public func setLearned(_ answer: @escaping @Sendable (FilingLesson) -> FilingLearned?) {
        state.withLock { $0.learned = answer }
    }

    /// Scripts where documents belong.
    public func setAdvice(_ answer: @escaping @Sendable (FilingQuestion) -> FilingAdvice?) {
        state.withLock { $0.advice = answer }
    }

    /// The documents it was asked to read, in order.
    public var requests: [ContentRequest] { state.withLock { $0.requests } }
    /// The lessons it was given, in order.
    public var lessons: [FilingLesson] { state.withLock { $0.lessons } }
    /// The documents it was asked the place of, in order.
    public var questions: [FilingQuestion] { state.withLock { $0.questions } }

    func record(for request: ContentRequest) -> FilingRecord? {
        state.withLock { state -> @Sendable (ContentRequest) -> FilingRecord? in
            state.requests.append(request)
            return state.record
        }(request)
    }

    func learn(_ lesson: FilingLesson) -> FilingLearned? {
        state.withLock { state -> @Sendable (FilingLesson) -> FilingLearned? in
            state.lessons.append(lesson)
            return state.learned
        }(lesson)
    }

    func advice(on question: FilingQuestion) -> FilingAdvice? {
        state.withLock { state -> @Sendable (FilingQuestion) -> FilingAdvice? in
            state.questions.append(question)
            return state.advice
        }(question)
    }
}

extension ScriptedModuleHost {
    /// Records the request and gives the scripted record.
    public func filingRecord(moduleID: String, request: ContentRequest) async throws
        -> FilingRecord?
    {
        filing.record(for: request)
    }

    /// Records the lesson and gives what is scripted to be learned.
    public func filingLearned(moduleID: String, lesson: FilingLesson) async throws
        -> FilingLearned?
    {
        filing.learn(lesson)
    }

    /// Records the question and gives the scripted advice.
    public func filingAdvice(moduleID: String, question: FilingQuestion) async throws
        -> FilingAdvice?
    {
        filing.advice(on: question)
    }
}
