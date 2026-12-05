import Testing
import TreewiseCore

/// A name that fits its pattern, with a typo in the part a field takes, spelled as the
/// document spells it (ADR 0169). Every name here is made up.
@Suite struct SpellingRepairTests {
    private static let fields = [
        NameTemplate.Field(name: "sender", kind: .text),
        NameTemplate.Field(name: "text", kind: .text),
        NameTemplate.Field(name: "number", kind: .number),
    ]

    private func repaired(_ name: String, sender: String, pattern: String = "{sender} - {text}")
        throws -> String?
    {
        let template = try NameTemplate.parse(pattern, fields: Self.fields).get()
        return SpellingRepair.repairing(
            name, kind: .file, template: template, fixed: [:], values: ["sender": .text(sender)])
    }

    @Test func spellsTheSenderAsTheDocumentDoes() throws {
        #expect(
            try repaired("Ab Lumun Advies - Offerte.pdf", sender: "Ab Lumen Advies")
                == "Ab Lumen Advies - Offerte.pdf")
    }

    @Test func keepsTheNamesCase() throws {
        #expect(
            try repaired("Ab Lumun Advies - Offerte.pdf", sender: "AB LUMEN ADVIES")
                == "Ab Lumen Advies - Offerte.pdf")
    }

    /// A document often gives a sender shorter, or as its web address writes it: the words
    /// it is nearly the start of are repaired, in the name's own form.
    @Test(arguments: ["Ab Lumen", "Ablumen", "AB LUMEN RUIMTELIJK ADVIES"])
    func repairsTheStartOfASenderInTheNamesForm(read: String) throws {
        #expect(
            try repaired("Ab Lumun Ruimtelijk Advies - Offerte.pdf", sender: read)
                == "Ab Lumen Ruimtelijk Advies - Offerte.pdf")
    }

    @Test func repairsALetterLeftOut() throws {
        #expect(
            try repaired("Milieudient Noord - Besluit.pdf", sender: "Milieudienst Noord")
                == "Milieudienst Noord - Besluit.pdf")
    }

    @Test(arguments: [
        ("Marvello Floors", "Mavello-floors"),  // another form, as a misread logo gives
        ("Cobalt Floors", "Cobalt-floors"),  // only spaces, hyphens and case differ
        ("Cobalt", "Cobalt Floors"),  // the name holds its start
        ("Delta Drukwerk", "Ember Bouw"),  // another sender
        ("Ab Lumen Advies", "Ab Lumen Advies"),  // the same
    ])
    func repairsNoNameThatIsNoTypo(written: String, read: String) throws {
        #expect(try repaired("\(written) - Offerte.pdf", sender: read) == nil)
    }

    @Test func repairsOnlyTheSender() throws {
        let template = try NameTemplate.parse("{text} {number}", fields: Self.fields).get()
        #expect(
            SpellingRepair.repairing(
                "Offerte 12345.pdf", kind: .file, template: template, fixed: [:],
                values: ["text": .text("Offerta"), "number": .text("12346")]) == nil)
    }

    @Test func repairsNoNameThatDoesNotFit() throws {
        #expect(try repaired("Ab Lumun Advies.pdf", sender: "Ab Lumen Advies") == nil)
    }
}
