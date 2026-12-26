import Foundation
import Testing
import TreewiseCore
import TreewiseModuleInterface
import TreewiseTestSupport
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
        #expect(
            names == [
                "date", "invoice", "folder", "year", "seq", "month", "quarter", "half",
                "week",
            ])
    }

    // MARK: - Fields from contents (ADR 0159)

    private static let contents = [
        NameTemplate.Field(name: "date", kind: .date),
        NameTemplate.Field(name: "date", kind: .date, source: .content),
        NameTemplate.Field(name: "text", kind: .text),
        NameTemplate.Field(name: "sender", kind: .text),
        NameTemplate.Field(name: "kind", kind: .documentKind),
    ]

    /// Without an add-on that reads contents, `{date}` is the file's date.
    @Test func aDateWithoutContentsIsTheFilesDate() {
        let keywords = CompletionKeywords.pattern(fields: Self.builtIn, on: Self.day)
        #expect(keywords.map(\.name).prefix(2) == ["date", "text"])
        #expect(keywords.first?.what == "Date of the file")
    }

    /// `{date}` is the file's date with such an add-on too (ADR 0209).
    @Test func aDateWithContentsIsTheFilesDateBesideTheDocuments() {
        let keywords = CompletionKeywords.pattern(fields: Self.contents, on: Self.day)
        #expect(keywords.map(\.name).prefix(3) == ["date", "date:c", "text"])
        #expect(keywords.prefix(2).map(\.what) == ["Date of the file", "Date in the document"])
    }

    /// The fields of an add-on that is off come last, each saying which add-on fills them,
    /// so the list can fold them away under its name.
    @Test func theFieldsOfAnAddOnThatIsOffComeLastWithItsName() {
        let keywords = CompletionKeywords.pattern(
            fields: Self.builtIn, offAddOns: [("Advanced", Self.contents)], on: Self.day)
        let off = keywords.filter { $0.offAddOn != nil }
        #expect(off.map(\.name) == ["date:c", "sender", "kind"])
        #expect(off.allSatisfy { $0.offAddOn == "Advanced" })
        #expect(keywords.suffix(off.count).map(\.name) == off.map(\.name))
    }

    /// Every keyword and format offered, short and long, is one a pattern takes (ADR 0209).
    @Test func everyFormOfferedIsOneAPatternTakes() {
        let keywords = CompletionKeywords.pattern(fields: Self.contents, on: Self.day)
        let fields = Self.contents + NameTemplate.Field.suppliedByTreewise
        for keyword in keywords {
            let names = [keyword.name] + [keyword.longName].compactMap { $0 } + keyword.sourcedNames
            let formats = keyword.formats.flatMap { [$0.format] + [$0.longForm].compactMap { $0 } }
            let forms = names + formats.map { keyword.name + ":" + $0 }
            for form in forms {
                let read = NameTemplate.parse("{\(form)}", fields: fields)
                #expect((try? read.get()) != nil, "\(form)")
            }
        }
    }

    @Test func aKindOffersAWordForEachKindAndTheLanguages() {
        let kind = CompletionKeywords.pattern(fields: Self.contents, on: Self.day)
            .first { $0.name == "kind" }
        let formats = kind?.formats.map(\.format) ?? []
        #expect(formats.first?.split(separator: "|").count == DocumentKind.allCases.count)
        #expect(formats.contains("@nl") && formats.contains("@en") && formats.contains("@de"))
        #expect(formats.contains("Nota"))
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
        #expect(
            keywords.map(\.name) == [
                "date", "text", "invoice", "folder", "year", "seq", "month",
                "quarter", "half", "week",
            ])
    }

    /// Each form shows what it gives today, and `next` what it goes by (ADR 0207).
    @Test func aPeriodShowsEachOfItsForms() {
        let keywords = CompletionKeywords.pattern(fields: Self.builtIn, on: Self.day)
        let shown = { (name: String) in
            let keyword = keywords.first { $0.name == name }
            return [keyword?.example] + (keyword?.formats.map(\.example) ?? [])
        }
        #expect(shown("quarter") == ["4", "3", "1", nil, "4"])
        #expect(shown("half") == ["2", "1", "1", nil, "2"])
        #expect(shown("week") == ["49", "48", "50", nil, "49"])
        #expect(shown("month").prefix(4) == ["11", "10", "12", nil])
        #expect(keywords.first { $0.name == "quarter" }?.letter == "Q")
        #expect(keywords.first { $0.name == "year" }?.formats.map(\.example) == ["26", "2025"])
    }

    /// Only where an add-on reads the document's date (ADR 0207).
    @Test func thePeriodOfTheDateInTheDocumentIsOfferedWhereThatDateIsRead() {
        let date = NameTemplate.Field(name: "date", kind: .date)
        let content = NameTemplate.Field(name: "date", kind: .date, source: .content)
        for (fields, isOffered) in [([date], false), ([date, content], true)] {
            let month = CompletionKeywords.pattern(fields: fields, on: Self.day)
                .first { $0.name == "month" }
            let offered = month?.formats.first { $0.format == "c" }
            #expect((offered?.example == "11") == isOffered)
        }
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

    /// Every text a row of the list can write for `keyword`: as it is, and with each format.
    private static func writings(of keyword: CompletionKeyword) -> [String] {
        [keyword.letter + "{\(keyword.name)}"]
            + keyword.formats.map { keyword.letter + "{\(keyword.name):\($0.format)}" }
    }

    @Test func everyCommandRowRuns() {
        for keyword in CompletionKeywords.command(on: Self.day) {
            for written in Self.writings(of: keyword) {
                #expect(CommandText("echo " + written).problem == nil, "\(written)")
            }
        }
    }

    @Test func everyPatternRowReads() {
        let fields = Self.invoices + Self.builtIn + NameTemplate.Field.suppliedByTreewise
        for keyword in CompletionKeywords.pattern(
            fields: Self.invoices + Self.builtIn, on: Self.day)
        {
            for written in Self.writings(of: keyword) {
                let read = NameTemplate.parse("Scan " + written, fields: fields)
                #expect((try? read.get()) != nil, "\(written)")
            }
        }
    }

    @Test(arguments: [true, false])
    func everyTemplateRowIsAFoldersName(atRoot: Bool) {
        for keyword in CompletionKeywords.template(atRoot: atRoot, on: Self.day) {
            for written in Self.writings(of: keyword) {
                let name = "Archive " + written
                let tree =
                    atRoot
                    ? FolderTree(name: name)
                    : FolderTree(name: "Household", folders: [FolderTree(name: name)])
                #expect(throws: Never.self, "\(written)") { try tree.checkTemplate() }
            }
        }
    }

    // MARK: - Add-ons that are off

    private static let freeAddOn = AddOnDescription(
        id: AddOnDescription.defaultModuleID, contentTypes: ["public.item"], neededContent: [],
        fields: builtIn, defaultTemplate: "{text}", isFree: true, name: "Free")
    private static let paidAddOn = AddOnDescription(
        id: "paid", contentTypes: ["public.item"], neededContent: [.text],
        fields: builtIn + [NameTemplate.Field(name: "sender", kind: .text)],
        defaultTemplate: "{sender}", name: "Paid", replaces: [AddOnDescription.defaultModuleID])
    private static let other = AddOnDescription(
        id: "other", contentTypes: ["public.item"], neededContent: [], fields: invoices,
        defaultTemplate: "{invoice}", isFree: true, name: "Other")

    /// A paid add-on without a licence is off, and the free one it would replace is on.
    @MainActor @Test func anAddOnThatMayNotWorkIsOff() {
        let split = CompletionKeywords.addOns(
            [Self.freeAddOn, Self.paidAddOn], mayWork: { $0 != "paid" },
            preferences: AddOnPreferences())
        #expect(split.on.map(\.name) == ["Free"])
        #expect(split.off.map(\.name) == ["Paid"])
    }

    /// An add-on another one that is on replaces is not off: its fields are that one's too.
    @MainActor @Test func anAddOnReplacedByOneThatWorksIsNotOff() {
        let split = CompletionKeywords.addOns(
            [Self.freeAddOn, Self.paidAddOn], mayWork: { _ in true },
            preferences: AddOnPreferences())
        #expect(split.on.map(\.name) == ["Paid"])
        #expect(split.off.isEmpty)
    }

    /// Unlicensed, or nil for a licence that cannot be checked.
    @MainActor @Test(arguments: [ModuleLicenceState.unlicensed, nil])
    func anAddOnTheHostSaysMayNotWorkIsOff(state: ModuleLicenceState?) async {
        let host = ScriptedModuleHost(modules: [Self.freeAddOn, Self.paidAddOn], answers: [:])
        if let state {
            host.setLicenceState(state, for: "paid")
        } else {
            host.failLicenceChecks(of: "paid")
        }
        let split = await CompletionKeywords.addOns(
            from: host, licence: .none, preferences: AddOnPreferences())
        #expect(split.off.map(\.name) == ["Paid"])
    }

    /// A paid add-on that answers no licence state needs none, as in the overview.
    @MainActor @Test func anAddOnWithoutALicenceStateWorks() async {
        let host = ScriptedModuleHost(modules: [Self.freeAddOn, Self.paidAddOn], answers: [:])
        let split = await CompletionKeywords.addOns(
            from: host, licence: .none, preferences: AddOnPreferences())
        #expect(split.on.map(\.name) == ["Paid"])
        #expect(split.off.isEmpty)
    }

    @MainActor @Test func anAddOnTurnedOffInSettingsIsOff() {
        var preferences = AddOnPreferences()
        let catalog = [AddOnDescription.defaultModuleID, "other"]
        preferences.setOn("other", on: false, catalog: catalog)
        let split = CompletionKeywords.addOns(
            [Self.freeAddOn, Self.other], mayWork: { _ in true }, preferences: preferences)
        #expect(split.on.map(\.name) == ["Free"])
        #expect(split.off.map(\.name) == ["Other"])
    }

    @Test func insertFieldLeavesOutTheFieldsOfAddOnsThatAreOff() {
        let keywords = [
            CompletionKeyword(name: "text"), CompletionKeyword(name: "sender", offAddOn: "Other"),
        ]
        #expect(CompletionKeywords.insertable(keywords).map(\.name) == ["text"])
    }

    @Test(arguments: [
        ("date", "", "{date:.}"), ("date:c", "", "{date:c:.}"),
        ("sender", "", "{sender}"), ("quarter", "Q", "Q{quarter}"),
    ])
    func insertFieldPutsAFieldAsAPatternTakesIt(name: String, letter: String, token: String) {
        #expect(
            CompletionKeywords.inserted(CompletionKeyword(name: name, letter: letter)) == token)
    }
}
