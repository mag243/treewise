import Testing
import TreewiseCore

/// A name that names its kind of document otherwise than the folder's pattern writes it gets
/// a repair row, read from the name alone (ADR 0171). Every name here is made up.
@Suite struct NameReviewKindRepairTests {
    private func plan(
        _ name: String, pattern: String = "{text} - {kind:@nl}", declined: Set<String> = []
    ) throws -> NameReviewRules.Plan? {
        let fields =
            [NameTemplate.Field(name: "text", kind: .text)] + NameTemplate.Field.suppliedByTreewise
        let template = try NameTemplate.parse(pattern, fields: fields).get()
        return NameReviewRules.plan(
            for: .init(name: name, kind: .file, handledBy: ["m"]),
            in: .init(name: "Folder", alwaysSkipped: [], declinedRepairs: declined),
            scope: .wholeFolder,
            modules: [.init(id: "m", template: template)])
    }

    @Test func aFittingNameWithAnotherWordForItsKindGetsARepairAboveTheLine() throws {
        let plan = try plan("Acme - Nota.pdf")
        #expect(
            plan?.repair
                == NameProposal(
                    name: "Acme - Factuur.pdf", moduleID: NameProposal.treewiseID, repair: .kind))
        #expect(plan?.isHidden == false)
        #expect(plan?.modulesToAsk == [])
    }

    /// No document is behind it, so Approve All takes it.
    @Test func aKindRepairNeedsNoApprovalOfItsOwn() throws {
        #expect(try plan("Acme - Nota.pdf")?.needsOwnApproval == false)
    }

    /// A word that only nearly names a kind may be another word, as `Letters`.
    @Test(arguments: ["Factur", "Letters"])
    func aKindReadFromANearWordNeedsItsOwnApproval(word: String) throws {
        let plan = try plan("Acme - \(word).pdf")
        #expect(plan?.repair?.repair == .kind)
        #expect(plan?.needsOwnApproval == true)
    }

    @Test func aShortWordNearAKindGetsNoRepair() throws {
        #expect(try plan("Acme - Note.pdf")?.repair == nil)
    }

    @Test func aKindRepairTheUserSkippedIsNotOfferedAgain() throws {
        let key = SpellingRepair.declineKey(name: "Acme - Nota.pdf", repaired: "Acme - Factuur.pdf")
        let plan = try plan("Acme - Nota.pdf", declined: [key])
        #expect(plan?.repair == nil)
        #expect(plan?.isHidden == true)
    }

    @Test func aNameWithItsKindInAnotherCaseGetsARepair() throws {
        #expect(try plan("Acme - factuur.pdf")?.repair?.name == "Acme - Factuur.pdf")
    }

    @Test func aNameWithStraySpacesAndAnotherWordGetsBothRepaired() throws {
        let plan = try plan("Acme  - Nota.pdf")
        #expect(plan?.repair?.name == "Acme - Factuur.pdf")
        #expect(plan?.repair?.repair == .kind)
    }

    @Test func aNameWithTheRightWordStaysBehindTheLine() throws {
        let plan = try plan("Acme - Factuur.pdf")
        #expect(plan?.repair == nil)
        #expect(plan?.isHidden == true)
    }
}
