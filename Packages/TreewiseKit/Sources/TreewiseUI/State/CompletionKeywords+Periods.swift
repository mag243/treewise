import TreewiseCore

/// The keywords of a name pattern for the period a file is about, each form with what it
/// gives on a day (ADR 0207).
extension CompletionKeywords {
    private static let before = "-1"
    private static let after = "+1"
    private static let next = "next"
    private static let monthsName = "MMMM"

    /// `{month}`, `{quarter}`, `{half}` or `{week}` as a name pattern takes it.
    static func period(
        _ field: NameTemplate.Field, on day: FolderTemplateValues.Day
    ) -> CompletionKeyword {
        var formats = [
            format(before, text("One earlier"), of: field, on: day),
            format(after, text("One later"), of: field, on: day),
            CompletionFormat(next, what: text("The one after the last in this folder")),
        ]
        if field.name == CompletionKeywords.month {
            formats += [monthsName, monthsName + ":" + before].map {
                format($0, "", of: field, on: day)
            }
        }
        return CompletionKeyword(
            name: field.name, letter: letters[field.name] ?? "", formats: formats,
            what: names[field.name].map { text($0) } ?? "",
            example: example("{\(field.name)}", on: day))
    }

    /// `{year}` in a name pattern, which can be moved where it stands on its own.
    static func movableYear(on day: FolderTemplateValues.Day) -> CompletionKeyword {
        CompletionKeyword(
            name: NameTemplate.Field.year.name,
            formats: CompletionFormat.years(on: day) + [
                format(before, text("One earlier"), of: .year, on: day)
            ], what: text("Year"))
    }

    /// What a period a document names is, besides the one of its date.
    static func inDocument(_ field: NameTemplate.Field) -> String {
        field.name == month ? text("Month in the document") : text("Quarter in the document")
    }

    private static let month = "month"
    /// The letter a period is mostly written with, as in folder templates (ADR 0100).
    private static let letters = ["quarter": "Q", "half": "H"]
    private static var names: [String: String.LocalizationValue] {
        ["month": "Month", "quarter": "Quarter", "half": "Half Year", "week": "Week"]
    }

    private static func format(
        _ written: String, _ what: String, of field: NameTemplate.Field,
        on day: FolderTemplateValues.Day
    ) -> CompletionFormat {
        CompletionFormat(
            written, what: what, example: example("{\(field.name):\(written)}", on: day))
    }

    /// The name a pattern makes for a file of `day`.
    private static func example(_ pattern: String, on day: FolderTemplateValues.Day) -> String? {
        let template = try? NameTemplate.parse(
            pattern, fields: NameTemplate.Field.suppliedByTreewise
        ).get()
        let date = SuggestedDate(
            year: day.year, month: day.month, day: day.day, source: .fileSystem)
        return template?.names(
            from: [:],
            context: .init(siblingNames: [], currentName: "", fileYear: day.year, date: date)
        ).first?.name
    }
}
