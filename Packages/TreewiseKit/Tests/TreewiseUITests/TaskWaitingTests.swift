import Testing
import TreewiseTestSupport

@testable import TreewiseUI

/// Waiting a moment for something before a window opens without it.
@Suite struct TaskWaitingTests {
    @Test func whatIsThereInTimeIsGiven() async {
        #expect(await Task { 12 }.value(within: .seconds(60)) == 12)
    }

    @Test func whatTakesLongerIsNotWaitedFor() async {
        let gate = Gate()
        await gate.close()
        let slow = Task {
            await gate.pass()
            return 12
        }
        #expect(await slow.value(within: .zero) == nil)
        await gate.open()
        #expect(await slow.value == 12, "it goes on")
    }
}
