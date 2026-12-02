import Testing
import TreewiseCore

/// The fields a proposed name leaves open travel with it, so the overview can say why
/// (ADR 0159).
@Suite struct NameProposalGapsTests {
    private static let item: FileItem.ID = "/f/scan0042.pdf"
    private static let fields =
        [
            NameTemplate.Field(name: "date", kind: .date),
            NameTemplate.Field(name: "text", kind: .text),
        ]
        + NameTemplate.Field.suppliedByTreewise

    private func newSession() -> NameProposalSession {
        NameProposalSession(
            items: [.init(id: Self.item, folder: "/f", originalName: "scan0042.pdf", kind: .file)],
            moduleOrder: ["first", "second"])
    }

    @Test func aProposalNamesTheFieldsItLeavesOpen() throws {
        let template = try NameTemplate.parse(
            "{date:yyyy.MM.dd} {sender} - {number}", fields: Self.fields
        ).get()
        let proposals = NameProposal.make(
            from: [["date": .date(year: 2026, month: 3, day: 12)]], template: template,
            moduleID: "first", folderName: "f", suggestedDate: nil)
        #expect(proposals.first?.gaps == ["sender", "number"])
    }

    @Test func theRowNamesTheCurrentOptionsOpenFields() {
        var session = newSession()
        session.add(
            [NameProposal(name: "2026.03.12 ▮", moduleID: "first", gaps: ["sender"])],
            to: Self.item)
        #expect(session.entry(Self.item)?.currentGaps == ["sender"])
    }

    @Test func anOptionWithoutGapsHasNoneToExplain() {
        var session = newSession()
        session.add([NameProposal(name: "2026.03.12 Notes", moduleID: "first")], to: Self.item)
        #expect(session.entry(Self.item)?.currentGaps == [])
    }

    @Test func aTypedNameHasNoOpenFieldsToExplain() {
        var session = newSession()
        session.add(
            [NameProposal(name: "2026.03.12 ▮", moduleID: "first", gaps: ["sender"])],
            to: Self.item)
        session.edit(Self.item, to: "2026.03.12 Acme")
        #expect(session.entry(Self.item)?.currentGaps == [])
    }
}
