import Testing

@testable import TreewiseCore

/// Which options a choice of parts gives a file, and in which order (ADR 0064, addition of
/// 2026-12-18). The names are invented.
@Suite struct NameChoiceOffersTests {
    private static let fields =
        [
            NameTemplate.Field(name: "date", kind: .date),
            NameTemplate.Field(name: "text", kind: .text),
        ] + NameTemplate.Field.fromContents + NameTemplate.Field.suppliedByTreewise
    private static let taxes =
        "{date:yyyy.MM.dd} Tax Office - <VAT {year}.Q{seq:4}|Payroll {year}.{seq:12}|{text}>"
    private static let withInvoices =
        "{date:yyyy.MM.dd} <Tax Office - VAT {year}.Q{seq:4}|{sender} - {kind} {seq}|{text}>"
    private static let folder = [
        "2025.04.20 Tax Office - VAT 2025.Q1.pdf", "2025.07.20 Tax Office - VAT 2025.Q2.pdf",
        "2025.10.20 Tax Office - VAT 2025.Q3.pdf", "2025.09.24 Tax Office - Payroll 2025.08.pdf",
        "2025.10.24 Tax Office - Payroll 2025.09.pdf", "2026.01.15 Acme - Invoice 44.pdf",
    ]
    private static let date = NameTemplate.Value.date(year: 2026, month: 3, day: 20)

    private func names(
        _ pattern: String, _ values: [String: NameTemplate.Value], current: String,
        folder: [String] = folder
    ) throws -> [String] {
        let template = try NameTemplate.parse(pattern, fields: Self.fields).get()
        let folderNames = FolderNames(folder + [current]).writtenRight(by: template)
        return NameProposal.make(
            from: [values], template: template, moduleID: "m", folderName: "Taxes",
            suggestedDate: nil, folderNames: folderNames, currentName: current
        ).map(\.name)
    }

    @Test func offersItsOwnTextFirstToANameThatSaysSomething() throws {
        let values = ["date": Self.date, "text": .text("Late filing notice")]
        #expect(
            try names(Self.taxes, values, current: "Late filing notice.pdf") == [
                "2026.03.20 Tax Office - Late filing notice", "2026.03.20 Tax Office - VAT 2025.Q4",
                "2026.03.20 Tax Office - Payroll 2025.10",
            ])
    }

    @Test func offersTheNextPeriodsFirstToANameThatSaysNothing() throws {
        #expect(
            try names(Self.taxes, ["date": Self.date], current: "scan0042.pdf") == [
                "2026.03.20 Tax Office - VAT 2025.Q4", "2026.03.20 Tax Office - Payroll 2025.10",
                "2026.03.20 Tax Office - \(NameTemplate.gap)",
            ])
    }

    @Test func keepsThePartTheNameFitsFirst() throws {
        let values = ["date": Self.date, "text": .text("VAT 2025.Q3")]
        let offered = try names(
            Self.taxes, values, current: "2025.10.20 Tax Office - VAT 2025.Q3.pdf")
        #expect(offered.first == "2026.03.20 Tax Office - VAT 2025.Q3")
    }

    /// A part for invoices is no option for a document whose kind is not known.
    @Test func offersNoPartWithAGapForAFieldFromTheDocument() throws {
        let values = ["date": Self.date, "text": .text("Contract"), "sender": .text("Bolt")]
        #expect(
            try names(Self.withInvoices, values, current: "Contract.pdf") == [
                "2026.03.20 Contract", "2026.03.20 Tax Office - VAT 2025.Q4",
            ])
    }

    @Test func offersThePartWhenTheDocumentGivesEveryFieldOfIt() throws {
        var values = ["date": Self.date, "sender": NameTemplate.Value.text("Bolt")]
        values["kind"] = .text(DocumentKind.invoice.rawValue)
        let offered = try names(Self.withInvoices, values, current: "scan0051.pdf")
        #expect(offered.contains("2026.03.20 Bolt - Invoice 45"), "\(offered)")
    }

    /// What the document says of a file goes before the name the file happens to have.
    @Test func offersAPartTheDocumentFillsBeforeTheNamesOwnText() throws {
        var values = ["date": Self.date, "text": .text("invoice 2291"), "sender": .text("Bolt")]
        values["kind"] = .text(DocumentKind.invoice.rawValue)
        #expect(
            try names(Self.withInvoices, values, current: "invoice_2291.pdf") == [
                "2026.03.20 Bolt - Invoice 45", "2026.03.20 invoice 2291",
                "2026.03.20 Tax Office - VAT 2025.Q4",
            ])
    }

    /// A part joined by spaces alone is a part for a kind all the same.
    @Test func offersNoPartWithAGapWhateverJoinsItsFields() throws {
        let values = ["date": Self.date, "text": .text("Contract"), "sender": .text("Bolt")]
        let offered = try names(
            "{date:yyyy.MM.dd} <Tax Office - VAT {year}.Q{seq:4}|{sender} {kind}|{text}>", values,
            current: "Contract.pdf")
        #expect(offered == ["2026.03.20 Contract", "2026.03.20 Tax Office - VAT 2025.Q4"])
    }

    /// With no part to offer, the parts stay, so the file has a name to fill in.
    @Test func keepsThePartsWhenNoneIsOffered() throws {
        let offered = try names(
            "<{sender} - Invoice|{sender} - Quote>", ["text": .text("Contract")],
            current: "Contract.pdf")
        #expect(offered == [])
        let withKind = try names(
            "<{sender} - {kind}|{number} - {kind}>", ["sender": .text("Bolt")],
            current: "Contract.pdf")
        #expect(withKind == ["Bolt - \(NameTemplate.gap)"])
    }

    /// The pattern's date is no part of what the name says: without one the text is still first.
    @Test func offersItsOwnTextFirstWithoutADate() throws {
        let offered = try names(
            Self.taxes, ["text": .text("Late filing notice")], current: "Late filing notice.pdf")
        #expect(offered.first == "\(NameTemplate.gap) Tax Office - Late filing notice")
    }

    /// A pattern without a series reads none of the folder's names.
    @Test func leavesTheNamesAsTheyAreForAPatternWithoutASeries() throws {
        let template = try NameTemplate.parse("Tax Office - {text}", fields: Self.fields).get()
        let names = FolderNames(["Tax Ofice - Letter.pdf"])
        #expect(names.writtenRight(by: template) == names)
    }

    /// Without a choice, a field without a value leaves a gap to fill in, as it did.
    @Test func leavesAGapInAPatternWithoutAChoice() throws {
        let values = ["date": Self.date, "sender": NameTemplate.Value.text("Bolt")]
        #expect(
            try names("{date:yyyy.MM.dd} {sender} - {kind}", values, current: "scan0051.pdf")
                == ["2026.03.20 Bolt - \(NameTemplate.gap)"])
    }

    /// A name that misspells its series' fixed text has taken its period all the same.
    @Test func countsANameThatNearlyFitsInItsSeries() throws {
        let folder = Self.folder + ["2025.11.24 Tax Ofice - Payroll 2025.10.pdf"]
        let offered = try names(
            Self.taxes, ["date": Self.date], current: "scan0042.pdf", folder: folder)
        #expect(offered.contains("2026.03.20 Tax Office - Payroll 2025.11"), "\(offered)")
    }
}
