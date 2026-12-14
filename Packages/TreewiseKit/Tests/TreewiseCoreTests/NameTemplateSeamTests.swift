import Testing
import TreewiseCore

/// No text twice in a row between two fields (ADR 0165): where `{text}` stands side by side
/// with another field, the second leaves out the whole words that repeat the end of the first.
@Suite struct NameTemplateSeamTests {
    private static let fields =
        [
            NameTemplate.Field(name: "date", kind: .date),
            NameTemplate.Field(name: "sender", kind: .text),
            NameTemplate.Field(name: "subject", kind: .text),
            NameTemplate.Field(name: "text", kind: .text),
        ]
        + NameTemplate.Field.suppliedByTreewise

    private func name(
        _ pattern: String, sender: String, text: String, subject: String = "Report"
    ) throws -> String? {
        try NameTemplate.parse(pattern, fields: Self.fields).get().name(from: [
            "date": .date(year: 2026, month: 6, day: 25), "sender": .text(sender),
            "subject": .text(subject), "text": .text(text),
        ])
    }

    @Test func leavesOutASenderTheTextRepeats() throws {
        let made = try name(
            "a{date:yyyy.MM.dd} {sender} {text}", sender: "Gemeente Groene Zandrug",
            text: "Gemeente Groene Zandrug - Advies Duurzaamheid")
        #expect(made == "a2026.06.25 Gemeente Groene Zandrug Advies Duurzaamheid")
    }

    @Test func leavesOutTheWordsTheEndOfTheFirstFieldRepeats() throws {
        let made = try name(
            "{sender} {text}", sender: "Groene Zandrug", text: "Zandrug Advies")
        #expect(made == "Groene Zandrug Advies")
    }

    @Test func ignoresCaseAndAccents() throws {
        let made = try name("{sender} {text}", sender: "ACME", text: "Acmé report")
        #expect(made == "ACME report")
    }

    /// A second field that repeats all of it goes, with what stood between them.
    @Test func leavesOutASecondFieldThatRepeatsItAll() throws {
        let made = try name("{sender} - {text}", sender: "Acme", text: "Acme")
        #expect(made == "Acme")
    }

    @Test func keepsTheSameTextFurtherApart() throws {
        let made = try name(
            "{sender} {date:yyyy.MM.dd} {text}", sender: "Zandrug", text: "Zandrug Advies")
        #expect(made == "Zandrug 2026.06.25 Zandrug Advies")
    }

    @Test func keepsWhatOneValueSaysTwice() throws {
        let made = try name("{sender} {text}", sender: "Acme", text: "Bora Bora photos")
        #expect(made == "Acme Bora Bora photos")
    }

    @Test func keepsAWordThatOnlyStartsTheSame() throws {
        let made = try name("{sender} {text}", sender: "Acme", text: "Acmeco report")
        #expect(made == "Acme Acmeco report")
    }

    /// Text of the pattern's own between the fields keeps them apart.
    @Test func keepsFieldsThePatternsWordsKeepApart() throws {
        let made = try name("{sender} of {text}", sender: "Acme", text: "Acme report")
        #expect(made == "Acme of Acme report")
    }

    @Test func leavesOutAFieldTheTextEndsWith() throws {
        let made = try name("{text} - {sender}", sender: "Acme", text: "Report Acme")
        #expect(made == "Report Acme")
    }

    /// A run of fields before `{text}` counts as one: the rest of an old name starts with
    /// the first of them, not with the one beside it.
    @Test func leavesOutARunOfFieldsTheTextRepeats() throws {
        let made = try name(
            "{date:yyyy.MM.dd} {sender} - {subject} - {text}", sender: "Acme",
            text: "Acme - 90091 - Change of meter", subject: "90091")
        #expect(made == "2026.06.25 Acme - 90091 - Change of meter")
    }

    /// The pattern may join the fields otherwise than the old name did.
    @Test func leavesOutARunJoinedOtherwiseThanInTheText() throws {
        let made = try name(
            "{sender} {subject} - {text}", sender: "Acme",
            text: "Acme - 90091 - Change of meter", subject: "90091")
        #expect(made == "Acme 90091 - Change of meter")
    }

    /// The pattern's own words end a run of fields.
    @Test func keepsARunThePatternsWordsEnd() throws {
        let made = try name(
            "{sender} no {subject} - {text}", sender: "Acme", text: "Acme no 90091 - Change",
            subject: "90091")
        #expect(made == "Acme no 90091 - Acme no 90091 - Change")
    }

    /// A field the pattern itself repeats stays twice: the user chose it.
    @Test func keepsAFieldThePatternRepeats() throws {
        let made = try name("{date:yyyy.MM.dd} {sender} - {sender}", sender: "Acme", text: "")
        #expect(made == "2026.06.25 Acme - Acme")
    }

    /// Two fields other than `{text}` that give the same value both stay.
    @Test func keepsTwoOtherFieldsThatSayTheSame() throws {
        let made = try name("{sender} {subject}", sender: "Acme", text: "", subject: "Acme")
        #expect(made == "Acme Acme")
    }
}
