import Foundation
import Testing
import TreewiseCore
import TreewiseUI

/// Which keywords each pattern field completes (ADR 0156).
@Suite struct CompletionKeywordsTests {
    private static let day = FolderTemplateValues.Day(year: 2026, month: 11, day: 30)
    private static let builtIn = [
        NameTemplate.Field(name: "date", kind: .date),
        NameTemplate.Field(name: "text", kind: .text),
    ]
    private static let invoices = [
        NameTemplate.Field(name: "date", kind: .date),
        NameTemplate.Field(name: "invoice", kind: .number),
    ]

    @Test func aCommandCompletesTheKeywordsOfInsertKeyword() {
        let names = CompletionKeywords.command(on: Self.day).map(\.name)
        #expect(
            names == [
                "folder", "folder:path", "selection", "selection:path", "repo", "repo:path", "date",
                "year",
            ])
    }

    @Test func aCommandsDateShowsTodayInItsFormats() {
        let date = CompletionKeywords.command(on: Self.day).first { $0.name == "date" }
        #expect(date?.formats.first?.example == "2026-11-30")
    }

    @Test func anAddOnsPatternCompletesItsFieldsAndTreewisesOwn() {
        let names = CompletionKeywords.pattern(fields: Self.invoices, on: Self.day).map(\.name)
        #expect(names == ["date", "invoice", "folder", "year", "seq"])
    }

    @Test func aFieldsKindGivesItsFormats() {
        let keywords = CompletionKeywords.pattern(fields: Self.builtIn, on: Self.day)
        let formats = Dictionary(uniqueKeysWithValues: keywords.map { ($0.name, $0.formats) })
        #expect(formats["date"]?.isEmpty == false)
        #expect(formats["text"]?.map(\.format) == ["lower", "upper", "title"])
        #expect(formats["folder"]?.isEmpty == true)
        #expect(formats["seq"]?.isEmpty == false)
    }

    @Test func aSavedPatternCompletesEveryAddOnsFieldsOnce() {
        let keywords = CompletionKeywords.savedPattern(
            addOns: [("File Name Patterns", Self.builtIn), ("Invoices", Self.invoices)],
            on: Self.day)
        #expect(keywords.map(\.name) == ["date", "text", "invoice", "folder", "year", "seq"])
    }

    @Test func aFieldOnlyOneAddOnFillsSaysWhichInASavedPattern() {
        let keywords = CompletionKeywords.savedPattern(
            addOns: [("File Name Patterns", Self.builtIn), ("Invoices", Self.invoices)],
            on: Self.day)
        #expect(keywords.first { $0.name == "invoice" }?.what == "Invoices")
        #expect(keywords.first { $0.name == "date" }?.what != "Invoices")
    }

    @Test func aTemplatesRootTakesTheNumberAndNoRepeat() {
        let names = CompletionKeywords.template(atRoot: true, on: Self.day).map(\.name)
        #expect(names.contains("seq"))
        #expect(!names.contains("month") && !names.contains("quarter"))
    }

    @Test func aFolderBelowTheRootTakesTheRepeatsWithTheirLetters() {
        let keywords = CompletionKeywords.template(atRoot: false, on: Self.day)
        #expect(!keywords.map(\.name).contains("seq"))
        #expect(keywords.first { $0.name == "quarter" }?.letter == "Q")
        #expect(keywords.first { $0.name == "half" }?.letter == "H")
        #expect(keywords.first { $0.name == "month" }?.formats.first?.format == "MM MMMM")
    }
}
