import Testing
import TreewiseCore
import TreewiseModuleInterface

@testable import TreewiseFileNamePatternsModule

/// What `PatternRecognizer` finds in a folder's names beyond `TemplateDeriver`'s simpler
/// reading (ADR 0067, ADR 0159). The names are invented, in the shapes real folders have.
@Suite struct PatternRecognizerTests {
    private func recognize(_ names: [String], folder: String = "Documents") -> String? {
        PatternRecognizer.template(fromNames: names, folderName: folder)
    }

    @Test func findsAChoiceOfPartsWithTheirSeries() {
        let names = [
            "2025.07.16 Tax - Sales 2025.Q2.pdf",
            "2025.10.15 Tax - Sales 2025.Q3.pdf", "2026.01.16 Tax - Sales 2025.Q4.pdf",
            "2025.12.18 Tax - Payroll 2025.11.pdf", "2026.01.21 Tax - Payroll 2025.12.pdf",
            "2026.02.18 Tax - Payroll 2026.01.pdf", "2026.03.02 Tax - Letter about the audit.pdf",
        ]
        #expect(
            recognize(names)
                == "{date:yyyy.MM.dd} Tax - <Sales {year}.Q{seq:4}|Payroll {year}.{seq:12}|{text}>")
    }

    /// A choice describes a folder of a few kinds of names. Pairs of names that happen to
    /// be alike among many others are no such kinds: the folder then has the plain pattern.
    @Test func offersNoChoiceWhoseSeriesHoldTooFewOfTheNames() {
        let names = [
            "2025.02.03 Acme Home - 31-205518 - Phase 1 contract.pdf",
            "2025.04.07 Acme Home - 32-205604 - Phase 2 contract.pdf",
            "2025.05.12 Town Hall - 5830117264 - Notice of fees.pdf",
            "2025.08.01 Town Hall - 5830259041 - Notice of fees.pdf",
            "2025.03.09 Bakery - R41907 - Cake for the party.pdf",
            "2025.06.21 Waterworks - 38250467 - New meter 10 pipes.pdf",
            "2025.09.30 Garden Centre - TS418802 - Hedge and soil.pdf",
            "2025.11.02 Print Shop - 90358 - 40 posters.pdf",
        ]
        #expect(
            FileNamePatternsModule().derivedTemplate(fromNames: names, folderName: "Bills")
                == "{date:yyyy.MM.dd} {text}")
    }

    @Test func findsTheSeriesTheFreeModuleReadsAsText() {
        let names = [
            "2026.01.16 Taxes - VAT 2025.Q4.pdf", "2026.01.21 Taxes - Payroll 2025.12.pdf",
            "2026.02.18 Taxes - Payroll 2026.01.pdf", "2026.04.16 Taxes - VAT 2026.Q1.pdf",
            "2026.03.18 Taxes - Payroll 2026.02.pdf", "2026.07.16 Taxes - VAT 2026.Q2.pdf",
        ]
        #expect(
            recognize(names)
                == "{date:yyyy.MM.dd} Taxes - <VAT {year}.Q{seq:4}|Payroll {year}.{seq:12}>")
    }

    @Test func findsADateInTheMiddle() {
        let names = [
            "Invoice 2026-03-01 Northwind.pdf", "Invoice 2026-03-14 Harbor Print.pdf",
            "Invoice 2026-04-02 Northwind.pdf",
        ]
        #expect(recognize(names) == "Invoice {date:yyyy-MM-dd} {text}")
    }

    @Test func findsAYearAndAQuarter() {
        let names = ["Report 2025 Q3.pdf", "Report 2025 Q4.pdf", "Report 2026 Q1.pdf"]
        #expect(recognize(names) == "Report {year} Q{seq:4}")
    }

    @Test func findsAYearAndAMonth() {
        let names = ["Salary 2026-01.pdf", "Salary 2026-02.pdf", "Salary 2026-03.pdf"]
        #expect(recognize(names) == "Salary {year}-{seq:12}")
    }

    @Test func findsTheFolderAmongFixedWords() {
        let names = [
            "Holiday 2026 - Beach - 01.heic", "Holiday 2026 - Beach - 02.heic",
            "Holiday 2026 - Dunes - 03.heic",
        ]
        #expect(recognize(names, folder: "Holiday 2026") == "{folder} - {text} - {seq}")
    }

    @Test func leavesAFolderWithoutAPatternAlone() {
        #expect(recognize(["notes.txt", "Beach.jpg", "Budget tracker.xlsx", "letter.pdf"]) == nil)
    }

    @Test func needsEnoughNames() {
        #expect(recognize(["Report 2025 Q3.pdf", "Report 2025 Q4.pdf"]) == nil)
    }

    /// The folders `TemplateDeriver` reads, which the recognizer must read at least as well.
    @Test(arguments: [
        [
            "2026.01.16 Taxes - VAT 2025.Q4.pdf", "2026.01.21 Taxes - Payroll 2025.12.pdf",
            "2026.02.18 Taxes - Payroll 2026.01.pdf", "2026.04.16 Taxes - VAT 2026.Q1.pdf",
            "2026.03.18 Taxes - Payroll 2026.02.pdf", "2026.07.16 Taxes - VAT 2026.Q2.pdf",
        ],
        [
            "2025.03.17 Green Advice - Offer survey - 9 Oak Lane.pdf",
            "2025.07.31 Purchase agreement 9 Oak Lane.pdf",
            "2025.11.04 Nature Co - P25024 - Quick scan 9 Oak Lane.pdf",
            "2026.03.19 Municipality - Final advice.pdf", "2026.06.17 Bank overview.png",
        ],
    ])
    func readsTheFreeModulesFoldersAtLeastAsWell(_ names: [String]) throws {
        let module = FileNamePatternsModule()
        let recognized = try #require(
            module.derivedTemplate(fromNames: names, folderName: "Documents", licence: .none))
        let fields = FileNamePatternsModule.fields + NameTemplate.Field.suppliedByTreewise
        let template = try NameTemplate.parse(recognized, fields: fields).get()
        let fits = names.map(ProposedName.stem(of:)).count { template.matches($0) }
        #expect(fits * 5 >= names.count * 4, "\(recognized) fits \(fits) of \(names.count)")
    }

    @Test func offersOtherPatternsAfterTheBestOne() {
        let names = [
            "2025.07.16 Tax - Sales 2025.Q2.pdf",
            "2025.10.15 Tax - Sales 2025.Q3.pdf", "2026.01.16 Tax - Sales 2025.Q4.pdf",
            "2025.12.18 Tax - Payroll 2025.11.pdf", "2026.01.21 Tax - Payroll 2025.12.pdf",
            "2026.02.18 Tax - Payroll 2026.01.pdf", "2026.03.18 Tax - Payroll 2026.02.pdf",
            "2026.03.02 Tax - Letter about the audit.pdf",
        ]
        let templates = FileNamePatternsModule().derivedTemplates(
            fromNames: names, folderName: "Documents", licence: .none)
        #expect(
            templates.first
                == "{date:yyyy.MM.dd} Tax - <Sales {year}.Q{seq:4}|Payroll {year}.{seq:12}|{text}>")
        #expect(
            templates.contains("{date:yyyy.MM.dd} Tax - Payroll {year}.{seq:12}"), "half fit it")
        #expect(templates.contains("{date:yyyy.MM.dd} Tax - {text}"), "the simpler reading")
    }

    @Test func findsADateWithAMonthsNameAndItsLanguage() {
        let names = [
            "Minutes 14 maart 2026.pdf", "Minutes 2 april 2026.pdf", "Minutes 9 mei 2026.pdf",
        ]
        #expect(recognize(names) == "Minutes {date:d MMMM yyyy@nl}")
    }

    @Test func findsAMonthAndAYearAfterWords() {
        let names = [
            "Bank statement March 2026.pdf", "Bank statement April 2026.pdf",
            "Bank statement May 2026.pdf",
        ]
        #expect(recognize(names) == "Bank statement {date:MMMM yyyy@en}")
    }

    @Test func findsAShortMonthsName() {
        let names = [
            "03 Mär 2026 Rechnung.pdf", "17 Apr 2026 Rechnung.pdf", "02 Okt 2026 Rechnung.pdf",
        ]
        #expect(recognize(names) == "{date:dd MMM yyyy@de} Rechnung")
    }

    @Test func findsAWordMoreAtTheEndOfASeries() {
        let names = [
            "Payroll 2026.01.pdf", "Payroll 2026.02.pdf", "Payroll 2026.03.pdf",
            "Payroll 2026.03 correction.pdf",
        ]
        #expect(recognize(names) == "Payroll {year}.{seq:12}[ correction]")
    }

    @Test func takesInSeveralNamesWithAWordMoreOnce() {
        let names = [
            "Payroll 2026.01.pdf", "Payroll 2026.02.pdf", "Payroll 2026.03.pdf",
            "Payroll 2026.01 final.pdf", "Payroll 2026.02 final.pdf", "Letter.pdf",
        ]
        #expect(recognize(names) == "Payroll {year}.{seq:12}[ final]")
    }

    @Test func leavesDifferentWordsAtTheEndOfASeriesOut() {
        let names = [
            "Payroll 2026.01.pdf", "Payroll 2026.02.pdf", "Payroll 2026.03.pdf",
            "Payroll 2026.03 correction.pdf", "Payroll 2026.02 copy.pdf",
        ]
        #expect(recognize(names) == "Payroll {year}.{seq:12}")
    }

    @Test func leavesAnEndingWithASignOfATemplateOut() {
        let names = [
            "Payroll 2026.01.pdf", "Payroll 2026.02.pdf", "Payroll 2026.03.pdf",
            "Payroll 2026.03 [correction.pdf",
        ]
        #expect(recognize(names) == "Payroll {year}.{seq:12}")
    }

    @Test func leavesAWordThatMostOfASeriesHaveAsItIs() {
        let names = [
            "Payroll 2026.01 final.pdf", "Payroll 2026.02 final.pdf", "Payroll 2026.03 final.pdf",
            "Payroll 2026.04.pdf",
        ]
        #expect(recognize(names) == "Payroll {year}.{seq:12} final")
    }

    @Test func leavesTheLanguageOutWhenTheNamesDoNotTellIt() {
        let names = ["Notes April 2026.txt", "Notes August 2026.txt", "Notes September 2026.txt"]
        #expect(recognize(names) == "Notes {date:MMMM yyyy}")
    }

    /// A tax folder: two series by period from one sender, and letters between them, one a
    /// correction with a word more. Invented names in the shape of a real folder.
    private static let taxLetters = [
        "2025.04.22 Belastingdienst - Omzetbelasting 2025.Q1.pdf",
        "2025.07.21 Belastingdienst - Omzetbelasting 2025.Q2.pdf",
        "2025.10.20 Belastingdienst - Omzetbelasting 2025.Q3.pdf",
        "2026.01.19 Belastingdienst - Omzetbelasting 2025.Q4.pdf",
        "2025.11.24 Belastingdienst - Loonheffingen 2025.10.pdf",
        "2025.12.22 Belastingdienst - Loonheffingen 2025.11.pdf",
        "2026.01.26 Belastingdienst - Loonheffingen 2025.12.pdf",
        "2026.02.23 Belastingdienst - Loonheffingen 2026.01.pdf",
        "2026.03.05 Belastingdienst - Loonheffingen 2026.01 correctie.pdf",
        "2025.03.12 Belastingdienst - Voorlopige aanslag inkomstenbelasting 2025.pdf",
        "2025.09.03 Belastingdienst - Brief over betalingsregeling.pdf",
        "2026.02.02 Belastingdienst - Herinnering aangifte.pdf",
    ]

    @Test func findsTheSeriesOfATaxFolderAmongItsLetters() {
        #expect(
            recognize(Self.taxLetters, folder: "Belastingen")
                == "{date:yyyy.MM.dd} Belastingdienst - <Omzetbelasting {year}.Q{seq:4}|Loonheffingen {year}.{seq:12}[ correctie]|{text}>"
        )
    }

    /// Two names that happen to be alike are no kind of the folder: a part of a choice
    /// holds at least three names (ADR 0064).
    @Test func makesNoPartOfAChoiceFromTwoNames() {
        let names =
            Array(Self.taxLetters.prefix(9)) + [
                "2025.06.11 Belastingdienst - Kenmerk 4411.pdf",
                "2025.08.19 Belastingdienst - Kenmerk 5522.pdf",
                "2025.09.03 Belastingdienst - Brief over betalingsregeling.pdf",
            ]
        #expect(
            recognize(names, folder: "Belastingen")
                == "{date:yyyy.MM.dd} Belastingdienst - <Omzetbelasting {year}.Q{seq:4}|Loonheffingen {year}.{seq:12}[ correctie]|{text}>"
        )
    }

    /// Nor are three names among many: a part holds at least a tenth of the names.
    @Test func makesNoPartOfAChoiceFromAFewNamesAmongMany() {
        let quarters = (0..<16).map { index in
            let year = 2010 + index / 4
            return "\(year).04.22 Belastingdienst - Omzetbelasting \(year).Q\(index % 4 + 1).pdf"
        }
        let months = (0..<16).map { index in
            let (year, month) = (2010 + index / 12, String(format: "%02d", index % 12 + 1))
            return "\(year).02.1\(index % 10) Belastingdienst - Loonheffingen \(year).\(month).pdf"
        }
        let few = (1...3).map { "2025.06.1\($0) Belastingdienst - Kenmerk 44\($0)1.pdf" }
        let recognized = recognize(quarters + months + few, folder: "Belastingen")
        #expect(recognized?.contains("<Omzetbelasting") == true)
        #expect(recognized?.contains("Kenmerk") == false)
    }

    /// Twenty dated names, all but `odd` of them from one sender.
    private static func mostlyFromOneSender(odd: Int) -> [String] {
        let subjects = ["Invoice for the roof", "Quote", "Reminder", "Letter about the hedge"]
        let others = ["Bakery", "Town Hall", "Waterworks", "Print Shop"]
        return (0..<20).map { index in
            let date = "2025.\(String(format: "%02d", index % 12 + 1)).1\(index % 10)"
            let subject = subjects[index % subjects.count]
            return index < odd
                ? "\(date) \(others[index % others.count]) \(subject).pdf"
                : "\(date) Acme - \(subject).pdf"
        }
    }

    /// One odd name among twenty does not make the folder's pattern the plainer one that
    /// fits it too: what most names share stays fixed text (ADR 0067).
    @Test func keepsTheSharedSenderWhereOneNameIsOdd() {
        let templates = FileNamePatternsModule().derivedTemplates(
            fromNames: Self.mostlyFromOneSender(odd: 1), folderName: "Bills", licence: .none)
        #expect(templates == ["{date:yyyy.MM.dd} Acme - {text}"])
    }

    /// The largest sender of a mixed folder is no part of its pattern: the names of the
    /// others would be proposed with it (ADR 0067).
    @Test func leavesOutASenderFewerThanFourInFiveNamesShare() {
        let others = [
            "2025.01.10 Bakery - Cake.pdf", "2025.02.11 Town Hall 4471 notice.pdf",
            "2025.03.12 Waterworks, new meter (2).pdf", "2025.06.15 Dentist.pdf",
            "2025.04.13 Print Shop - 40 posters - paid.pdf", "2025.05.14 Bank statement 3.pdf",
            "2025.07.16 School - Trip to the zoo.pdf", "2025.08.17 Garage MOT 2025.pdf",
            "2025.09.18 Garden centre & co.pdf",
        ]
        let fromOne = Self.mostlyFromOneSender(odd: 0).prefix(11)
        let templates = FileNamePatternsModule().derivedTemplates(
            fromNames: others + fromOne, folderName: "Bills", licence: .none)
        #expect(templates.first == "{date:yyyy.MM.dd} {text}")
    }

    @Test func offersTheTaxFoldersPatternsTheBestFirst() {
        let templates = FileNamePatternsModule().derivedTemplates(
            fromNames: Self.taxLetters, folderName: "Belastingen", licence: .none)
        #expect(
            templates == [
                "{date:yyyy.MM.dd} Belastingdienst - <Omzetbelasting {year}.Q{seq:4}|Loonheffingen {year}.{seq:12}[ correctie]|{text}>",
                "{date:yyyy.MM.dd} Belastingdienst - {text}",
            ])
    }
}
