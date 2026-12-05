import Testing
import TreewiseCore

/// What an add-on found in contents, with its candidates (ADR 0169).
@Suite struct ContentFindingsTests {
    @Test(arguments: [(-0.5, 0.0), (0.4, 0.4), (1.7, 1.0)])
    func keepsAScoreBetweenZeroAndOne(given: Double, kept: Double) {
        #expect(ScoredValue(.text("Acme"), score: given).score == kept)
    }

    /// A value from another process that cannot be written is left out, and a field with no
    /// candidate left has none (ADR 0057).
    @Test func leavesOutAValueThatCannotBeWritten() {
        let day = NameTemplate.Value.date(year: 2026, month: 2, day: 30)
        let findings = ContentFindings(
            values: ["date": day, "sender": .text("Acme")],
            candidates: ["date": [ScoredValue(day, score: 0.9)]])
        #expect(findings.wellFormed == ContentFindings(values: ["sender": .text("Acme")]))
    }

    @Test func isEmptyWithoutValuesOrCandidates() {
        #expect(ContentFindings().isEmpty)
        #expect(
            !ContentFindings(candidates: ["sender": [ScoredValue(.text("A"), score: 1)]]).isEmpty)
    }
}
