import Testing
import TreewiseCore
import TreewiseModuleInterface
import TreewiseTestSupport

@testable import TreewiseUI

/// What the contents gave reaches the add-on with every candidate (ADR 0169).
extension NameReviewModelTests {
    /// The candidates the contents gave go with the values (ADR 0169).
    @Test func carriesTheCandidatesTheContentsGave() async {
        _ = addFile("scan.pdf")
        let host = host(
            modules: [Self.paidDescription], answers: [Self.paid: .success([[:]])])
        let candidates = ["company": [ScoredValue(.text("North"), score: 0.6)]]
        host.setContentValues(["company": .text("North")], for: Self.paid)
        host.setContentCandidates(candidates, for: Self.paid)
        _ = await model(host)
        #expect(host.requests.first?.contentCandidates == candidates)
    }
}
