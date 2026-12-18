import Testing
import TreewiseCore
import TreewiseModuleInterface

@testable import TreewiseFileNamePatternsModule

/// The pattern each kind of folder gets from its names alone (ADR 0064, ADR 0067): the table
/// the owner agreed on 2026-12-18, one row per kind of folder. A change to recognizing that
/// moves a row is a change of that table. The names are invented.
@Suite struct PatternTableTests {
    /// A kind of folder, by its names, and the pattern they give.
    struct Row: Sendable, CustomTestStringConvertible {
        let what: String
        let names: [String]
        let pattern: String
        /// Whether recognizing does not give this row its pattern yet.
        var isOpen = false

        var testDescription: String { what }
    }

    private static let subjects = [
        "Invoice for the roof", "Quote", "Reminder", "Letter about the hedge",
    ]
    private static let senders = ["Acme", "Bolt", "Cito", "Delta"]
    private static let taxChoice = "<VAT {year}.Q{seq:4}|Payroll {year}.{seq:12}|{text}>"

    private static func date(_ index: Int) -> String {
        "2025.\(String(format: "%02d", index % 12 + 1)).1\(index % 10)"
    }

    /// The tax letters of one sender: returns by quarter, payroll by month, a letter and
    /// two names without a date.
    static let taxes: [String] =
        (2023...2025).flatMap { year in
            (1...4).map { "\(year).0\($0 * 2).20 Tax Office - VAT \(year).Q\($0).pdf" }
        }
        + (1...9).map { "2025.0\($0).24 Tax Office - Payroll 2025.0\($0).pdf" }
        + ["2025.09.03 Tax Office - Payment plan.pdf", "Payment reminder.pdf", "scan0042.pdf"]

    static let invoices: [String] = (0..<8).map {
        "\(date($0)) \(senders[$0 % senders.count]) - Invoice \($0 + 41).pdf"
    }

    static let rows: [Row] = [
        Row(
            what: "1 everything from one sender",
            names: (0..<12).map { "\(date($0)) Acme - \(subjects[$0 % subjects.count]).pdf" },
            pattern: "{date:yyyy.MM.dd} Acme - {text}"),
        Row(
            what: "2 many senders, free text after them",
            names: (0..<12).map {
                "\(date($0)) \(senders[$0 % senders.count]) \(["Cake", "Meter", "Posters"][$0 % 3]).pdf"
            },
            pattern: "{date:yyyy.MM.dd} {text}"),
        Row(
            what: "3 mostly one sender, a few others",
            names: (0..<20).map {
                $0 < 4
                    ? "\(date($0)) \(["Bakery", "Town Hall", "Waterworks", "Print Shop"][$0]) "
                        + "\(subjects[$0]).pdf"
                    : "\(date($0)) Acme - \(subjects[$0 % subjects.count]).pdf"
            },
            // The sender of four in five names is no fixed text for the fifth (ADR 0067).
            pattern: "{date:yyyy.MM.dd} {text}"),
        Row(
            what: "4 two series of one sender and loose letters",
            names: taxes, pattern: "{date:yyyy.MM.dd} Tax Office - " + taxChoice),
        Row(
            what: "5 the same with one name that misspells the sender",
            names: taxes + ["2026.02.23 Tax Ofice - Payroll 2025.10.pdf"],
            pattern: "{date:yyyy.MM.dd} Tax Office - " + taxChoice),
        Row(
            what: "6 only invoices, from many senders",
            names: invoices, pattern: "{date:yyyy.MM.dd} {text} - Invoice {seq}"),
        Row(
            what: "7 two series of one sender beside invoices from many senders",
            names: taxes + invoices.prefix(4),
            pattern: "{date:yyyy.MM.dd} <Tax Office - VAT {year}.Q{seq:4}"
                + "|Tax Office - Payroll {year}.{seq:12}|{text}>"),
        Row(
            what: "8 many senders, the kind of document in a fixed place",
            names: (0..<12).map {
                "\(date($0)) \(senders[$0 % senders.count]) - "
                    + "\(["Invoice", "Quote", "Letter"][$0 % 3]) \(["roof", "kitchen"][$0 % 2]).pdf"
            },
            pattern: "{date:yyyy.MM.dd} {text}"),
        Row(
            what: "9 the document's number at the end",
            names: (0..<12).map {
                "\(date($0)) \(senders[$0 % senders.count]) Invoice \(1234 + $0 * 37).pdf"
            },
            // The numbers are read as a series, though they do not count on.
            pattern: "{date:yyyy.MM.dd} {text}", isOpen: true),
    ]

    @Test(arguments: rows) func givesTheFolderItsPattern(_ row: Row) {
        let templates = FileNamePatternsModule().derivedTemplates(
            fromNames: row.names, folderName: "Documents", licence: .none)
        withKnownIssue(isIntermittent: false) {
            #expect(templates.first == row.pattern, "\(templates)")
        } when: {
            row.isOpen
        }
    }
}
