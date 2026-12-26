import Foundation
import TreewiseCore

/// The keywords each field completes while a pattern is typed (ADR 0156), with what each is
/// and what it gives on a day: a command's, an add-on's pattern's, a saved pattern's, which
/// every add-on for names may fill, and a template folder's.
public enum CompletionKeywords {
    /// A command's keywords, those of Insert Keyword (ADR 0155).
    public static func command(on day: FolderTemplateValues.Day) -> [CompletionKeyword] {
        [
            CompletionKeyword(name: "folder", what: text("Folder’s Name")),
            CompletionKeyword(name: "folder:path", what: text("Folder’s Path")),
            CompletionKeyword(name: "selection", what: text("Selected Items’ Names")),
            CompletionKeyword(name: "selection:path", what: text("Selected Items’ Paths")),
            CompletionKeyword(name: "repo", what: text("Repository’s Name")),
            CompletionKeyword(name: "repo:path", what: text("Repository’s Path")),
            date(on: day),
            year(on: day),
        ]
    }

    /// An add-on's pattern: the fields the add-on gives, then those Treewise fills itself,
    /// then the fields of add-ons that are off (ADR 0159).
    public static func pattern(
        fields: [NameTemplate.Field],
        offAddOns: [(name: String, fields: [NameTemplate.Field])] = [],
        on day: FolderTemplateValues.Day
    ) -> [CompletionKeyword] {
        savedPattern(addOns: [("", fields)], offAddOns: offAddOns, on: day)
    }

    /// What Insert Field offers of `keywords`: those an add-on that is on, or Treewise,
    /// fills; those of add-ons that are off come only through the list that completes.
    public static func insertable(_ keywords: [CompletionKeyword]) -> [CompletionKeyword] {
        keywords.filter { $0.offAddOn == nil }
    }

    /// What choosing `keyword` in Insert Field puts in a pattern: a date in the format of the
    /// default pattern, any other field as it is.
    public static func inserted(_ keyword: CompletionKeyword) -> String {
        let name = keyword.name.hasPrefix("date") ? keyword.name + ":yyyy.MM.dd" : keyword.name
        return keyword.letter + "{" + name + "}"
    }

    /// A saved pattern, which every add-on for names may fill: each add-on's fields once, in
    /// their order, then Treewise's own; a field only some add-ons fill says which. A date
    /// comes with its sources, `{date:content}` where an add-on reads contents and
    /// `{date:file}`; the fields only add-ons that are off fill come last, each with the
    /// name of its add-on (ADR 0159).
    public static func savedPattern(
        addOns: [(name: String, fields: [NameTemplate.Field])],
        offAddOns: [(name: String, fields: [NameTemplate.Field])] = [],
        on day: FolderTemplateValues.Day
    ) -> [CompletionKeyword] {
        var order: [NameTemplate.Field] = []
        var fillers: [String: [String]] = [:]
        for addOn in addOns {
            for field in addOn.fields where !NameTemplate.Field.suppliedByTreewise.contains(field) {
                if fillers[field.valueKey] == nil { order.append(field) }
                fillers[field.valueKey, default: []].append(addOn.name)
            }
        }
        let readsContents = order.contains { $0.kind == .date && $0.source == .content }
        var keywords: [CompletionKeyword] = []
        for field in order where field.kind != .date || field.source == nil {
            let filledBy = fillers[field.valueKey] ?? []
            let which = filledBy.count < addOns.count ? filledBy.joined(separator: ", ") : nil
            guard field.kind == .date else {
                keywords.append(keyword(for: field, on: day, what: which))
                continue
            }
            keywords += dates(readsContents: readsContents, on: day, what: which)
        }
        let periods = NameTemplate.Field.periods
        keywords += NameTemplate.Field.suppliedByTreewise.filter { !periods.contains($0) }.map {
            $0 == .year ? movableYear(on: day) : keyword(for: $0, on: day, what: nil)
        }
        keywords += periods.map { period($0, on: day) }
        return keywords + offKeywords(offAddOns, besides: keywords, on: day)
    }

    /// The fields of add-ons that are off that no keyword offers yet, each with its add-on.
    private static func offKeywords(
        _ offAddOns: [(name: String, fields: [NameTemplate.Field])],
        besides keywords: [CompletionKeyword], on day: FolderTemplateValues.Day
    ) -> [CompletionKeyword] {
        var names = Set(keywords.map(\.name))
        var off: [CompletionKeyword] = []
        for addOn in offAddOns {
            for field in addOn.fields
            where !NameTemplate.Field.suppliedByTreewise.contains(field)
                && names.insert(field.valueKey).inserted
            {
                off.append(keyword(for: field, on: day, what: nil, offAddOn: addOn.name))
            }
        }
        return off
    }

    /// `{date}`, then `{date:content}` where an add-on reads contents, then `{date:file}`.
    private static func dates(
        readsContents: Bool, on day: FolderTemplateValues.Day, what which: String?
    ) -> [CompletionKeyword] {
        let formats = CompletionFormat.dates(on: day)
        let best =
            readsContents
            ? text("Date: from the document, else the file") : text("Date of the file")
        var dates = [
            CompletionKeyword(
                name: "date", formats: formats, what: which ?? best, example: formats.first?.example
            )
        ]
        if readsContents {
            dates.append(
                keyword(for: .init(name: "date", kind: .date, source: .content), on: day, what: nil)
            )
        }
        dates.append(
            keyword(for: .init(name: "date", kind: .date, source: .file), on: day, what: nil))
        return dates
    }

    /// A template folder's name: Insert Field's fields for the root, `atRoot`, or a folder
    /// below it (`TemplateFieldChoices`).
    public static func template(atRoot: Bool, on day: FolderTemplateValues.Day)
        -> [CompletionKeyword]
    {
        var keywords = [
            year(on: day),
            CompletionKeyword(
                name: "text", formats: CompletionFormat.cases(of: sampleText), what: text("Text")),
        ]
        if atRoot {
            keywords.append(
                CompletionKeyword(
                    name: "seq", formats: CompletionFormat.series, what: text("Number")))
        }
        keywords.append(date(on: day))
        if !atRoot {
            keywords += [
                CompletionKeyword(
                    name: "month", formats: CompletionFormat.months(on: day),
                    what: text("Each Month")),
                CompletionKeyword(
                    name: "quarter", letter: "Q", what: text("Each Quarter"), example: "Q1 … Q4"),
                CompletionKeyword(
                    name: "half", letter: "H", what: text("Each Half"), example: "H1, H2"),
            ]
        }
        return keywords
    }

    /// The words a text's cases are shown on.
    private static var sampleText: String { text("tax return") }

    private static func date(on day: FolderTemplateValues.Day) -> CompletionKeyword {
        let formats = CompletionFormat.dates(on: day)
        return CompletionKeyword(
            name: "date", formats: formats, what: text("Date"), example: formats.first?.example)
    }

    private static func year(on day: FolderTemplateValues.Day) -> CompletionKeyword {
        CompletionKeyword(
            name: "year", formats: CompletionFormat.years(on: day), what: text("Year"),
            example: String(day.year))
    }

    /// A field as a keyword, its formats by its kind; `what` in place of its kind's word.
    private static func keyword(
        for field: NameTemplate.Field, on day: FolderTemplateValues.Day, what: String?,
        offAddOn: String? = nil
    ) -> CompletionKeyword {
        let (formats, word): ([CompletionFormat], String) =
            switch (field.kind, field.source) {
            case (.date, .content): (CompletionFormat.dates(on: day), text("Date in the document"))
            case (.date, .file): (CompletionFormat.dates(on: day), text("Date of the file, always"))
            case (.date, nil): (CompletionFormat.dates(on: day), text("Date"))
            case (.text, _): (CompletionFormat.cases(of: sampleText), text("Text"))
            case (.number, let source): ([], source == nil ? text("Number") : inDocument(field))
            case (.fixed, _): ([], text("Folder’s Name"))
            // A period is made by `period`, with what each of its forms gives.
            case (.year, _), (.period, _): (CompletionFormat.years(on: day), text("Year"))
            case (.sequence, _): (CompletionFormat.series, text("Number in a Series"))
            case (.documentKind, _): (kindFormats, text("Kind of Document"))
            }
        return CompletionKeyword(
            name: field.valueKey, formats: formats, what: what ?? word,
            example: field.kind == .date ? formats.first?.example : nil, offAddOn: offAddOn)
    }

    /// What follows `{kind:`: a word for each kind in the app's language, Treewise's words
    /// in one language, and each word Treewise knows, by the kind it names (ADR 0159).
    private static var kindFormats: [CompletionFormat] {
        let language = DocumentKind.appLanguage
        let firsts = DocumentKind.allCases.compactMap { $0.words(in: language).first }
        let languages = DocumentKind.languages.map { code in
            CompletionFormat(
                "@" + code,
                what: Locale.current.localizedString(forLanguageCode: code) ?? code)
        }
        let words = DocumentKind.allCases.flatMap { kind in
            let what = kind.words(in: language).first ?? kind.rawValue
            return kind.allWords.map { CompletionFormat($0, what: what) }
        }
        return [
            CompletionFormat(firsts.joined(separator: "|"), what: text("One word for each kind"))
        ]
            + languages + words
    }

    static func text(_ key: String.LocalizationValue) -> String {
        String(localized: key, bundle: .module)
    }
}
