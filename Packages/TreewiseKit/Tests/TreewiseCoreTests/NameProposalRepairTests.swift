import Testing
import TreewiseCore

/// A proposal that repairs the name a file has says which rule made it, and the row's
/// option keeps it, so the overview can mark it and approve the repairs together
/// (ADR 0170). Every name here is made up.
@Suite struct NameProposalRepairTests {
    private static let item: FileItem.ID = "/f/Acme Rekening.pdf"
    private static let fields = [
        NameTemplate.Field(name: "date", kind: .date),
        NameTemplate.Field(name: "sender", kind: .text),
        NameTemplate.Field(name: "text", kind: .text),
    ]

    private func first(_ pattern: String, current: String, sender: String = "Acme")
        throws -> NameProposal?
    {
        let template = try NameTemplate.parse(pattern, fields: Self.fields).get()
        return NameProposal.make(
            from: [["sender": .text(sender), "text": .text("Rekening")]], template: template,
            moduleID: "m", folderName: "f", suggestedDate: nil, currentName: current
        ).first
    }

    @Test func marksAFixedTextWrittenRight() throws {
        let proposal = try first("Belastingdienst - {text}", current: "Belastngdienst - VAT.pdf")
        #expect(proposal?.name == "Belastingdienst - VAT")
        #expect(proposal?.repair == .fixedText)
    }

    @Test func marksASeparatorWrittenIn() throws {
        let proposal = try first("{sender} - {text}", current: "Acme Rekening.pdf")
        #expect(proposal?.name == "Acme - Rekening")
        #expect(proposal?.repair == .separator)
    }

    @Test func marksNoNewName() throws {
        let proposal = try first("{sender} - {text}", current: "scan0042.pdf")
        #expect(proposal?.name == "Acme - Rekening")
        #expect(proposal?.repair == nil)
    }

    private func session(with proposals: [NameProposal]) -> NameProposalSession {
        var session = NameProposalSession(
            items: [
                .init(id: Self.item, folder: "/f", originalName: "Acme Rekening.pdf", kind: .file)
            ],
            moduleOrder: ["m"])
        session.add(proposals, to: Self.item)
        return session
    }

    @Test func theRowKeepsTheRepairOfItsCurrentOption() {
        let session = session(with: [
            NameProposal(name: "Acme - Rekening", moduleID: "m", repair: .separator)
        ])
        #expect(session.entry(Self.item)?.currentRepair == .separator)
    }

    @Test func aRowWhoseCurrentOptionIsANewNameHasNoRepair() {
        let session = session(with: [
            NameProposal(name: "Acme - Rekening", moduleID: "m", repair: .separator),
            NameProposal(name: "Acme - Invoice", moduleID: "m"),
        ])
        var stepped = session
        stepped.step(Self.item, by: .next)
        #expect(stepped.entry(Self.item)?.currentRepair == nil)
    }

    @Test func aTypedNameHasNoRepair() {
        var session = session(with: [
            NameProposal(name: "Acme - Rekening", moduleID: "m", repair: .separator)
        ])
        session.edit(Self.item, to: "Acme - Rekening 2026")
        #expect(session.entry(Self.item)?.currentRepair == nil)
    }
}
