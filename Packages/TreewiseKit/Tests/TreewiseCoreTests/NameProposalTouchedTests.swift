import Testing
import TreewiseCore

/// Whether the user did something to a row, so that a late answer, as a sender read from
/// a logo, leaves it as the user left it (ADR 0163).
@Suite struct NameProposalTouchedTests {
    private static let item: FileItem.ID = "/f/scan.pdf"

    private func session() -> NameProposalSession {
        var session = NameProposalSession(
            items: [.init(id: Self.item, folder: "/f", originalName: "scan.pdf", kind: .file)],
            moduleOrder: ["first"])
        session.add(
            [
                NameProposal(name: "Heuvelrug", moduleID: "first"),
                NameProposal(name: "Other", moduleID: "first"),
            ], to: Self.item)
        return session
    }

    private func isTouched(_ session: NameProposalSession) -> Bool {
        session.entry(Self.item)?.isTouchedByUser ?? false
    }

    @Test func aRowAsProposedIsUntouched() {
        #expect(!isTouched(session()))
    }

    @Test func anApprovedRowIsTouched() {
        var session = session()
        _ = session.approve(Self.item)
        #expect(isTouched(session))
    }

    @Test func aSkippedRowIsTouched() {
        var session = session()
        session.skip(Self.item)
        #expect(isTouched(session))
    }

    @Test func anEditedRowIsTouched() {
        var session = session()
        session.edit(Self.item, to: "Mine")
        #expect(isTouched(session))
    }

    @Test func aRowSteppedToAnotherProposalIsTouched() {
        var session = session()
        session.step(Self.item, by: .next)
        #expect(isTouched(session))
    }
}
