import Testing
import TreewiseCore

/// A name that fits its pattern, with its sender written otherwise than its right spelling,
/// spelled right (ADR 0169, ADR 0171). Every name here is made up.
@Suite struct SpellingRepairTests {
    private static let fields = [
        NameTemplate.Field(name: "sender", kind: .text),
        NameTemplate.Field(name: "text", kind: .text),
        NameTemplate.Field(name: "number", kind: .number),
    ]

    private func repaired(
        _ name: String, documents: [String], kept: [RecognitionList.Sender] = [],
        forms: [String] = []
    ) throws -> String? {
        let template = try NameTemplate.parse("{sender} - {text}", fields: Self.fields).get()
        return SpellingRepair.repairing(
            name, kind: .file, template: template, fixed: [:],
            spellings: SenderSpellings(kept: kept, documents: documents), forms: forms)
    }

    private func repaired(_ name: String, sender: String) throws -> String? {
        try repaired(name, documents: [sender])
    }

    // MARK: - Typos

    @Test func spellsTheSenderAsTheDocumentDoes() throws {
        #expect(
            try repaired("Ab Lumun Advies - Offerte.pdf", sender: "Ab Lumen Advies")
                == "Ab Lumen Advies - Offerte.pdf")
    }

    @Test func keepsTheNamesCaseWhereTheDocumentWritesCapitals() throws {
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
        ("Cobalt", "Cobalt Floors"),  // the name holds its start, and the folder no other
        ("Delta Drukwerk", "Ember Bouw"),  // another sender
        ("Ab Lumen Advies", "Ab Lumen Advies"),  // the same
    ])
    func repairsNoNameThatIsWrittenRight(written: String, read: String) throws {
        #expect(try repaired("\(written) - Offerte.pdf", sender: read) == nil)
    }

    @Test func repairsOnlyTheSender() throws {
        let template = try NameTemplate.parse("{text} {number}", fields: Self.fields).get()
        #expect(
            SpellingRepair.repairing(
                "Offerte 12345.pdf", kind: .file, template: template, fixed: [:],
                spellings: SenderSpellings(documents: ["Offerta"])) == nil)
    }

    @Test func repairsNoNameThatDoesNotFit() throws {
        #expect(try repaired("Ab Lumun Advies.pdf", sender: "Ab Lumen Advies") == nil)
    }

    // MARK: - Case and punctuation

    @Test(arguments: ["kleine bakker", "KLEINE BAKKER", "Kleine-Bakker", "Kleine  Bakker"])
    func spellsASenderWrittenOtherwiseRight(written: String) throws {
        #expect(
            try repaired("\(written) - Brood.pdf", sender: "Kleine Bakker")
                == "Kleine Bakker - Brood.pdf")
    }

    /// A web address or a logo runs a sender's words together, which says nothing about
    /// where they break, so it never joins a name's words.
    @Test(arguments: [("Cobalt Floors", "Cobalt-floors"), ("Ab Lumen Advies", "Ablumen")])
    func aFormWithItsWordsRunTogetherJoinsNoWords(written: String, read: String) throws {
        #expect(try repaired("\(written) - Offerte.pdf", sender: read) == nil)
    }

    @Test func aDocumentInCapitalsSaysNothingAboutCase() throws {
        #expect(try repaired("kleine bakker - Brood.pdf", sender: "KLEINE BAKKER") == nil)
    }

    @Test func aDocumentInCapitalsStillRepairsAHyphen() throws {
        #expect(
            try repaired("kleine-bakker - Brood.pdf", sender: "KLEINE BAKKER")
                == "kleine bakker - Brood.pdf")
    }

    // MARK: - Which spelling is right

    @Test func capitalsAndSmallLettersBeatCapitals() throws {
        #expect(
            try repaired(
                "KLEINE BAKKER - Brood.pdf",
                documents: ["KLEINE BAKKER", "KLEINE BAKKER", "Kleine Bakker"])
                == "Kleine Bakker - Brood.pdf")
    }

    @Test func theSpellingMostDocumentsGiveWins() throws {
        #expect(
            try repaired(
                "Kleine-Bakker - Brood.pdf",
                documents: ["Kleine Bakker", "Kleine Bakker", "Kleine-Bakker"])
                == "Kleine Bakker - Brood.pdf")
    }

    @Test func documentsThatTieRepairNothing() throws {
        #expect(
            try repaired(
                "kleine bakker - Brood.pdf", documents: ["Kleine Bakker", "Kleine-Bakker"]) == nil)
    }

    @Test func theSpellingTheUserKeptWins() throws {
        #expect(
            try repaired(
                "Kleine Bakker - Brood.pdf", documents: ["Kleine Bakker"],
                kept: [.init(inDocument: "Kleine Bakker", inNames: "kleine bakker")])
                == "kleine bakker - Brood.pdf")
    }

    /// A spelling kept for a document form repairs the names that write the document's.
    @Test func aKeptSpellingWithOtherLettersRepairsTheDocumentsSpelling() throws {
        #expect(
            try repaired(
                "Acme Kabel - Offerte.pdf", documents: ["Acme Kabel"],
                kept: [.init(inDocument: "Acme Kabel", inNames: "Acme Kabl")])
                == "Acme Kabl - Offerte.pdf")
    }

    /// The user's own spelling says where its words break, so it joins a name's words too.
    @Test(arguments: [("Kleine Bakker", "Kleine-Bakker"), ("Ab Lumen", "Ablumen")])
    func aKeptSpellingWithItsWordsRunTogetherJoinsTheNamesWords(
        written: String, kept: String
    ) throws {
        #expect(
            try repaired(
                "\(written) - Brood.pdf", documents: [written],
                kept: [.init(inDocument: written, inNames: kept)]) == "\(kept) - Brood.pdf")
    }

    @Test func aKeptSpellingWithItsWordsRunTogetherRepairsATypoToo() throws {
        #expect(
            try repaired(
                "Kleine Baker - Brood.pdf", documents: ["Kleine Bakker"],
                kept: [.init(inDocument: "Kleine Bakker", inNames: "Kleine-Bakker")])
                == "Kleine-Bakker - Brood.pdf")
    }

    /// A file whose own document gives no sender is repaired from what other documents gave.
    @Test func aSpellingFromAnotherDocumentRepairsTheName() throws {
        #expect(
            try repaired("Ab Lumun - Advies.pdf", documents: ["Kleine Bakker", "Ab Lumen"])
                == "Ab Lumen - Advies.pdf")
    }

    // MARK: - Legal forms

    @Test(arguments: [
        ("Kleine Bakker", "Kleine Bakker B.V."), ("Kleine Bakker B.V.", "Kleine Bakker"),
    ])
    func aLegalFormIsNoDeviation(written: String, read: String) throws {
        #expect(try repaired("\(written) - Brood.pdf", sender: read) == nil)
    }

    @Test func aRepairKeepsTheNamesLegalForm() throws {
        #expect(
            try repaired("kleine bakker B.V. - Brood.pdf", sender: "Kleine Bakker")
                == "Kleine Bakker B.V. - Brood.pdf")
    }

    // MARK: - The start of a sender

    @Test func aShortFormTheFolderUsesEverywhereFits() throws {
        #expect(
            try repaired(
                "Acme - Kabel.pdf", documents: ["Acme Kabel"], forms: ["Acme", "Acme", "Acme"])
                == nil)
    }

    @Test func theWholeSenderBecomesTheShortFormMostOfTheFolderUses() throws {
        #expect(
            try repaired(
                "Acme Kabel - Offerte.pdf", documents: ["Acme Kabel"],
                forms: ["Acme", "Acme", "Acme Kabel"]) == "Acme - Offerte.pdf")
    }

    @Test func aShortFormBecomesTheWholeSenderMostOfTheFolderUses() throws {
        #expect(
            try repaired(
                "Acme - Offerte.pdf", documents: ["Acme Kabel"],
                forms: ["Acme", "Acme Kabel", "Acme Kabel"]) == "Acme Kabel - Offerte.pdf")
    }

    @Test func aTieBetweenFormsGoesToTheWholeSender() throws {
        #expect(
            try repaired(
                "Acme - Offerte.pdf", documents: ["Acme Kabel"], forms: ["Acme", "Acme Kabel"])
                == "Acme Kabel - Offerte.pdf")
    }

    @Test func aShortFormIsSpelledRightToo() throws {
        #expect(
            try repaired("ACME - Offerte.pdf", documents: ["Acme Kabel"]) == "Acme - Offerte.pdf")
    }

    @Test func aStartOfFewLettersStandsForNoSender() throws {
        #expect(try repaired("Van - Rekening.pdf", sender: "Van Dam Bouw") == nil)
    }
}
