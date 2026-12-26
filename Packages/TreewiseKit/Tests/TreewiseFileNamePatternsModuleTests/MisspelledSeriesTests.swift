import Testing
import TreewiseCore
import TreewiseModuleInterface

@testable import TreewiseFileNamePatternsModule

/// What a misspelling and a series from many senders do to a folder's pattern (ADR 0064,
/// addition of 2026-12-18). The names are invented.
@Suite struct MisspelledSeriesTests {
    private static let fields =
        FileNamePatternsModule.fields + NameTemplate.Field.suppliedByTreewise

    /// The sandbox's folder of tax letters: two series from one sender, a letter, three
    /// loose names, and one name that misspells the sender.
    private static let taxes: [String] =
        (2023...2025).flatMap { year in
            [("04", 1), ("07", 2), ("10", 3)].map { month, quarter in
                "\(year).\(month).2\(quarter) Tax Office - VAT \(year).Q\(quarter).pdf"
            } + ["\(year + 1).01.20 Tax Office - VAT \(year).Q4.pdf"]
        }
        + (1...12).map { month in
            let written = String(format: "%02d", month)
            return "2025.\(written).24 Tax Office - Payroll 2025.\(written).pdf"
        }.dropLast()
        + [
            "2025.09.03 Tax Office - Payment plan.pdf", misspelled,
            "Payment reminder.pdf", "scan0042.pdf", "2026-03-20 Late filing notice.pdf",
        ]
    private static let misspelled = "2026.02.23 Tax Ofice - Payroll 2026.01.pdf"
    private static let taxPattern =
        "{date:yyyy.MM.dd} Tax Office - <VAT {year}.Q{quarter:-1}|Payroll {year}.{month}|{text}>"

    private func recognize(_ names: [String], folder: String = "Taxes") -> String? {
        FileNamePatternsModule().derivedTemplates(
            fromNames: names, folderName: folder, licence: .none
        ).first
    }

    @Test func keepsTheSenderFixedWhereOneNameMisspellsIt() {
        #expect(recognize(Self.taxes) == Self.taxPattern)
    }

    /// The misspelled name does not fit the pattern and is offered written right.
    @Test func theMisspelledNameIsOfferedWrittenRight() throws {
        let pattern = try #require(recognize(Self.taxes))
        let template = try NameTemplate.parse(pattern, fields: Self.fields).get()
        let stem = ProposedName.stem(of: Self.misspelled)
        #expect(!template.matches(stem, fixed: [NameTemplate.Field.folder.name: "Taxes"]))
        #expect(
            template.correctedName(stem, fixed: [NameTemplate.Field.folder.name: "Taxes"])
                == "2026.02.23 Tax Office - Payroll 2026.01")
    }

    /// Three names write the sender right and one nearly: under four in five, so the names
    /// do not say which spelling is the right one.
    @Test func keepsTextWhereTooFewNamesShareOneSpelling() {
        let names = [
            "2025.01.20 Harbour Office - Report 1.pdf", "2025.02.20 Harbour Office - Report 2.pdf",
            "2025.03.20 Harbour Office - Report 3.pdf", "2025.04.20 Harbour Ofice - Report 4.pdf",
        ]
        #expect(recognize(names, folder: "Reports") == "{date:yyyy.MM.dd} {text} - Report {seq}")
    }

    /// Four names write it right and one nearly: four in five.
    @Test func fixesTextFourInFiveNamesShareAndTheFifthNearlyWrites() {
        let names = [
            "2025.01.20 Harbour Office - Report 1.pdf", "2025.02.20 Harbour Office - Report 2.pdf",
            "2025.03.20 Harbour Office - Report 3.pdf", "2025.04.20 Harbour Office - Report 4.pdf",
            "2025.05.20 Harbour Ofice - Report 5.pdf",
        ]
        let pattern = recognize(names, folder: "Reports")
        #expect(pattern == "{date:yyyy.MM.dd} Harbour Office - Report {seq}")
    }

    /// Senders that are no spellings of one name stay `{text}`, however many names one has.
    @Test func keepsTextWhereTheOddNameIsAnotherSender() {
        let names = [
            "2025.01.20 Harbour Office - Report 1.pdf", "2025.02.20 Harbour Office - Report 2.pdf",
            "2025.03.20 Harbour Office - Report 3.pdf", "2025.04.20 Harbour Office - Report 4.pdf",
            "2025.05.20 Customs House - Report 5.pdf",
        ]
        #expect(recognize(names, folder: "Reports") == "{date:yyyy.MM.dd} {text} - Report {seq}")
    }

    /// A series from many senders would be a part that starts with `{text}`, which fits the
    /// start of every name: it is no part, and its names do not count for the choice.
    /// The names of a series that is no part are held by the `{text}` at the end, so the
    /// parts share at their start only what those names start with too.
    @Test func makesNoPartThatStartsWithTextAndHoldsItsNamesAsText() throws {
        let senders = ["Acme", "Bolt", "Cito", "Delta"]
        let invoices = (1...4).map { month in
            "2026.0\(month).15 \(senders[month - 1]) - Invoice \(month + 40).pdf"
        }
        let dated = Self.taxes.filter { $0.hasPrefix("202") && !$0.hasPrefix("2026-") }
        let names = dated.filter { $0 != Self.misspelled } + invoices
        let pattern = try #require(recognize(names))
        #expect(
            pattern
                == "{date:yyyy.MM.dd} <Tax Office - VAT {year}.Q{quarter:-1}"
                + "|Tax Office - Payroll {year}.{month}|{text}>")
        let template = try NameTemplate.parse(pattern, fields: Self.fields).get()
        #expect(invoices.allSatisfy { template.matches(ProposedName.stem(of: $0), fixed: [:]) })
    }

    /// A reader that knows what the text is can ask for the part.
    @Test func keepsAPartThatStartsWithTextWhenAskedTo() {
        let senders = ["Acme", "Bolt", "Cito", "Delta"]
        let invoices = (1...4).map { month in
            "2026.0\(month).15 \(senders[month - 1]) - Invoice \(month + 40).pdf"
        }
        let dated = Self.taxes.filter { $0.hasPrefix("202") && !$0.hasPrefix("2026-") }
        let templates = FileNamePatternsModule().derivedTemplates(
            fromNames: dated.filter { $0 != Self.misspelled } + invoices, folderName: "Taxes",
            years: nil, partsStartingWithText: true)
        #expect(
            templates.first
                == "{date:yyyy.MM.dd} <Tax Office - VAT {year}.Q{quarter:-1}"
                + "|Tax Office - Payroll {year}.{month}|{text} - Invoice {seq}|{text}>")
    }

    /// With the names of such a series left out, the others hold too few for a choice.
    @Test func offersThePlainPatternWhereASeriesFromManySendersIsLarge() {
        let senders = ["Acme", "Bolt", "Cito", "Acme"]
        let invoices = (1...4).map { month in
            "2026.0\(month).15 \(senders[month - 1]) - Invoice 2026.0\(month).pdf"
        }
        let returns = (1...4).map { quarter in
            "2025.0\(quarter * 2).20 Tax Office - VAT 2025.Q\(quarter).pdf"
        }
        let pattern = recognize(invoices + returns, folder: "Administration")
        #expect(pattern == "{date:yyyy.MM.dd} {text}")
    }
}
