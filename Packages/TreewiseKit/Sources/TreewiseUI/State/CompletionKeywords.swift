import Foundation
import TreewiseCore

/// The keywords each field completes while a pattern is typed (ADR 0156), with what each is
/// and what it gives on a day: a command's, an add-on's pattern's, a saved pattern's, which
/// every add-on for names may fill, and a template folder's.
public enum CompletionKeywords {
    /// A command's keywords, those of Insert Keyword (ADR 0155).
    public static func command(on day: FolderTemplateValues.Day) -> [CompletionKeyword] {
        [
            CompletionKeyword(name: "folder", what: text("Folder's Name")),
            CompletionKeyword(name: "folder:path", what: text("Folder's Path")),
            CompletionKeyword(name: "selection", what: text("Selected Items' Names")),
            CompletionKeyword(name: "selection:path", what: text("Selected Items' Paths")),
            CompletionKeyword(name: "repo", what: text("Repository's Name")),
            CompletionKeyword(name: "repo:path", what: text("Repository's Path")),
            date(on: day),
            year(on: day),
        ]
    }

    /// An add-on's pattern: the fields the add-on gives, then those Treewise fills itself.
    public static func pattern(fields: [NameTemplate.Field], on day: FolderTemplateValues.Day)
        -> [CompletionKeyword]
    {
        savedPattern(addOns: [("", fields)], on: day)
    }

    /// A saved pattern, which every add-on for names may fill: each add-on's fields once, in
    /// their order, then Treewise's own; a field only some add-ons fill says which.
    public static func savedPattern(
        addOns: [(name: String, fields: [NameTemplate.Field])], on day: FolderTemplateValues.Day
    ) -> [CompletionKeyword] {
        var order: [NameTemplate.Field] = []
        var fillers: [String: [String]] = [:]
        for addOn in addOns {
            for field in addOn.fields where !NameTemplate.Field.suppliedByTreewise.contains(field) {
                if fillers[field.name] == nil { order.append(field) }
                fillers[field.name, default: []].append(addOn.name)
            }
        }
        let fields = order.map { field -> CompletionKeyword in
            let filledBy = fillers[field.name] ?? []
            let which = filledBy.count < addOns.count ? filledBy.joined(separator: ", ") : nil
            return keyword(for: field, on: day, what: which)
        }
        return fields
            + NameTemplate.Field.suppliedByTreewise.map { keyword(for: $0, on: day, what: nil) }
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
        for field: NameTemplate.Field, on day: FolderTemplateValues.Day, what: String?
    ) -> CompletionKeyword {
        let (formats, word): ([CompletionFormat], String) =
            switch field.kind {
            case .date: (CompletionFormat.dates(on: day), text("Date"))
            case .text: (CompletionFormat.cases(of: sampleText), text("Text"))
            case .number: ([], text("Number"))
            case .fixed: ([], text("Folder's Name"))
            case .year: (CompletionFormat.years(on: day), text("Year"))
            case .sequence: (CompletionFormat.series, text("Number in a Series"))
            case .documentKind: ([], text("Kind of Document"))
            }
        return CompletionKeyword(
            name: field.name, formats: formats, what: what ?? word,
            example: field.kind == .date ? formats.first?.example : nil)
    }

    private static func text(_ key: String.LocalizationValue) -> String {
        String(localized: key, bundle: .module)
    }
}
