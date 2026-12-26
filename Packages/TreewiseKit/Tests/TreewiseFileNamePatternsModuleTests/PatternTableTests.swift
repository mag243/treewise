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
        /// The first pattern, or nil when the names give none.
        let pattern: String?
        /// Whether recognizing does not give this row its pattern yet.
        var isOpen = false

        var testDescription: String { what }
    }

    private static let subjects = [
        "Invoice for the roof", "Quote", "Reminder", "Letter about the hedge",
    ]
    private static let senders = ["Acme", "Bolt", "Cito", "Delta"]
    private static let taxChoice = "<VAT {year}.Q{quarter:next}|Payroll {year}.{month}|{text}>"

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

    /// Invoices from many senders, each with the number its sender gave it.
    static let numbered: [String] = (0..<8).map {
        "\(date($0)) \(senders[$0 % senders.count]) - Invoice \(documentNumber($0)).pdf"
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
            pattern: "{date:yyyy.MM.dd} <Tax Office - VAT {year}.Q{quarter:next}"
                + "|Tax Office - Payroll {year}.{month}|{text}>"),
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
                "\(date($0)) \(senders[$0 % senders.count]) Invoice \(documentNumber($0)).pdf"
            },
            pattern: "{date:yyyy.MM.dd} {text}"),
        Row(
            what: "6b only invoices, from many senders, each with its own number",
            names: numbered, pattern: "{date:yyyy.MM.dd} {text}"),
        Row(
            what: "7b two series of one sender beside invoices with their own numbers",
            names: taxes + numbered.prefix(4),
            pattern: "{date:yyyy.MM.dd} <Tax Office - VAT {year}.Q{quarter:next}"
                + "|Tax Office - Payroll {year}.{month}|{text}>"),
        Row(
            what: "10b a series with one number far off",
            names: (1...9).map { "Photo \($0).jpg" } + ["Photo 100.jpg"],
            pattern: "Photo {seq}"),
        Row(
            what: "10 a series with names gone",
            names: [1, 2, 4, 7, 8, 11].map { "Photo \($0).jpg" },
            pattern: "Photo {seq}"),
        Row(
            what: "11 a series by a fixed step",
            names: [10, 20, 30, 40, 50].map { "\(date($0 / 10)) Report \($0).pdf" },
            pattern: "{date:yyyy.MM.dd} Report {seq:+10}"),
        Row(
            what: "11a three numbers by a fixed step, none gone",
            names: [10, 20, 30].map { "\(date($0 / 10)) Report \($0).pdf" },
            pattern: "{date:yyyy.MM.dd} Report {seq:+10}"),
        Row(
            what: "11e fewer than five numbers by a fixed step with one gone",
            names: [10, 20, 40, 50].map { "\(date($0 / 10)) Report \($0).pdf" },
            pattern: "{date:yyyy.MM.dd} Report {seq}"),
        Row(
            what: "11f fewer than five numbers by a step of two",
            names: [2, 4, 6, 8].map { "Photo \($0).jpg" },
            pattern: "Photo {seq}"),
        Row(
            what: "11b a series by a fixed step with a name gone, not starting on the step",
            names: [15, 25, 45, 55, 65].map { "\(date($0 / 10)) Report \($0).pdf" },
            pattern: "{date:yyyy.MM.dd} Report {seq:5+10}"),
        Row(
            what: "11c a series by a fixed step with a number off it",
            names: [10, 20, 30, 40, 50, 60, 70, 80, 90, 1005].map { "Plan \($0).pdf" },
            pattern: "Plan {seq}"),
        Row(
            what: "11d a word and a number by a fixed step",
            names: [100, 200, 300, 400, 500].map { "Plan \($0).pdf" },
            pattern: "Plan {seq:+100}"),
        Row(
            what: "12 a word with numbers that do not count on",
            names: (0..<6).map { "IMG \(documentNumber($0)).jpg" },
            pattern: nil),
    ]

    /// Numbers as documents carry them: rising, at no fixed distance.
    private static func documentNumber(_ index: Int) -> Int {
        let step = 37
        let unevenness = 11
        return 1234 + index * step + (index * index) % unevenness
    }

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
