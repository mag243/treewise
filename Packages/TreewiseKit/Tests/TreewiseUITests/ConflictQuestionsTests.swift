import Testing
import TreewiseCore
import TreewiseUI

/// The questions about names taken in one window, one at a time (ADR 0047).
@MainActor
@Suite struct ConflictQuestionsTests {
    private let questions = ConflictQuestions()

    private func item(_ name: String) -> FileItem {
        FileItem(id: FileItem.ID(name), name: name, kind: .file, parentID: "documents", volume: "v")
    }

    private func asking(about name: String) -> Task<ConflictDecision, Never> {
        let (resolver, item) = (questions.resolver(), item(name))
        return Task { await resolver.decide(existing: item, incoming: item) }
    }

    @Test func aSecondQuestionWaitsForTheAnswerToTheFirst() async {
        let first = asking(about: "a.txt")
        #expect(await eventually { questions.question?.name == "a.txt" })
        let second = asking(about: "b.txt")
        #expect(await eventually { questions.waitingCount == 1 })
        #expect(questions.question?.name == "a.txt")

        questions.answer(.replace, appliesToAll: false)
        #expect(await first.value == .replace)
        #expect(questions.question?.name == "b.txt")

        questions.answer(.keepBoth, appliesToAll: false)
        #expect(await second.value == .keepBoth)
        #expect(questions.question == nil)
    }

    @Test func anAnswerForAllHoldsForItsOwnOperation() async {
        let first = asking(about: "a.txt")
        #expect(await eventually { questions.question != nil })
        let second = asking(about: "b.txt")
        #expect(await eventually { questions.waitingCount == 1 })
        questions.answer(.replace, appliesToAll: true)
        #expect(await first.value == .replace)
        #expect(questions.question?.name == "b.txt")
        questions.answer(.stop, appliesToAll: false)
        #expect(await second.value == .stop)
    }

    /// Nobody can answer in a window that is closed, so nothing is replaced and no operation
    /// goes on waiting.
    @Test func aClosedWindowStopsWhatWaitsAndWhatAsksLater() async {
        let first = asking(about: "a.txt")
        #expect(await eventually { questions.question != nil })
        let second = asking(about: "b.txt")
        #expect(await eventually { questions.waitingCount == 1 })

        questions.close()

        #expect(await first.value == .stop)
        #expect(await second.value == .stop)
        #expect(questions.question == nil)
        #expect(await asking(about: "c.txt").value == .stop)
    }
}
