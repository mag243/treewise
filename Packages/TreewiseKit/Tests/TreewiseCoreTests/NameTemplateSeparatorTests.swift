import Testing
import TreewiseCore

/// A name that would fit but for the separator after a field, missing or written otherwise,
/// is offered with it written right where the module's values show the field ends
/// (ADR 0169). Every name here is made up.
@Suite struct NameTemplateSeparatorTests {
    private static let fields = [
        NameTemplate.Field(name: "date", kind: .date),
        NameTemplate.Field(name: "sender", kind: .text),
        NameTemplate.Field(name: "text", kind: .text),
    ]

    private func corrected(
        _ name: String, senders: [String], text: String = "",
        pattern: String = "{date:yyyy.MM.dd} {sender} - {text}"
    ) throws -> String? {
        let template = try NameTemplate.parse(pattern, fields: Self.fields).get()
        let values: [[String: NameTemplate.Value]] =
            senders.isEmpty
            ? [["text": .text(text)]] : senders.map { ["sender": .text($0), "text": .text(text)] }
        return template.correctedName(name, values: values)
    }

    /// The document gives the sender longer than the name writes it: the name keeps its own
    /// words, and only the separator is written.
    @Test func insertsTheSeparatorAfterTheStartOfTheSender() throws {
        #expect(
            try corrected("2026.12.05 Acme Rekening voor X", senders: ["Acme Kabel en Sloop"])
                == "2026.12.05 Acme - Rekening voor X")
    }

    @Test func insertsTheSeparatorAfterATwoWordSender() throws {
        #expect(
            try corrected("2026.12.05 Acme Kabel Rapport", senders: ["Acme Kabel"])
                == "2026.12.05 Acme Kabel - Rapport")
    }

    @Test func takesTheSenderInAnyCase() throws {
        #expect(
            try corrected("2026.12.05 ACME KABEL Rapport", senders: ["Acme Kabel"])
                == "2026.12.05 ACME KABEL - Rapport")
    }

    @Test func triesEveryOptionOfTheSender() throws {
        #expect(
            try corrected("2026.12.05 Kleine Bakker Brood", senders: ["Acme", "Kleine Bakker"])
                == "2026.12.05 Kleine Bakker - Brood")
    }

    @Test(arguments: [
        "2026.12.05 Acme-Rekening voor X", "2026.12.05 Acme – Rekening voor X",
        "2026.12.05 Acme -Rekening voor X", "2026.12.05 Acme: Rekening voor X",
    ])
    func writesASeparatorWrittenOtherwiseRight(name: String) throws {
        #expect(try corrected(name, senders: ["Acme"]) == "2026.12.05 Acme - Rekening voor X")
    }

    /// Without a value that shows where the sender ends, a guess from the words alone would
    /// split a two-word sender.
    @Test func insertsNoSeparatorWhereTheNameDoesNotStartWithTheSender() throws {
        #expect(
            try corrected("2026.12.05 Koopovereenkomst Dorpsstraat 1", senders: ["Ember Bouw"])
                == nil)
    }

    @Test func insertsNoSeparatorWithoutASender() throws {
        #expect(try corrected("2026.12.05 Acme Rekening voor X", senders: []) == nil)
    }

    /// A start of a few letters is too common a word to show where a sender ends.
    @Test func insertsNoSeparatorAfterAShortStartOfTheSender() throws {
        #expect(try corrected("2026.12.05 Van Rekening", senders: ["Van Dam Bouw"]) == nil)
    }

    /// The rest of the name is the old name itself, so it shows no field's end.
    @Test func takesNoEndFromTheRestOfTheName() throws {
        #expect(
            try corrected(
                "Rekening voor X Acme", senders: [], text: "Rekening voor X Acme",
                pattern: "{text} - {sender}") == nil)
    }

    /// The written-right name is the row's first proposal, before the one the values make,
    /// which would repeat the sender's start in the rest.
    @Test func proposesTheNameWithItsSeparatorFirst() throws {
        let template = try NameTemplate.parse(
            "{date:yyyy.MM.dd} {sender} - {text}", fields: Self.fields
        ).get()
        let proposals = NameProposal.make(
            from: [
                [
                    "date": .date(year: 2026, month: 12, day: 5),
                    "sender": .text("Acme Kabel en Sloop"), "text": .text("Acme Rekening voor X"),
                ]
            ], template: template, moduleID: "contents", folderName: "Bills", suggestedDate: nil,
            currentName: "2026.12.05 Acme Rekening voor X.pdf")
        #expect(proposals.first?.name == "2026.12.05 Acme - Rekening voor X")
    }

    @Test func leavesAFittingNameAlone() throws {
        #expect(try corrected("2026.12.05 Acme - Rekening voor X", senders: ["Acme"]) == nil)
    }
}
