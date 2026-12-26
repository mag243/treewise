import Foundation
import TreewiseCore

/// The keywords of a name pattern for the period a file is about, each form with what it
/// gives on a day (ADR 0207).
extension CompletionKeywords {
    private static let before = "-1"
    private static let after = "+1"
    private static let next = "next"
    private static let monthsName = "MMMM"

    /// `{month}`, `{quarter}`, `{half}` or `{week}` as a name pattern takes it, with that of
    /// the document's date where an add-on reads contents.
    static func period(
        _ field: NameTemplate.Field, readsContents: Bool, on day: FolderTemplateValues.Day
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
        let texts = names[field.name]
        let sources: [(NameTemplate.Field.Source, String.LocalizationValue?)] =
            [(.file, texts?.ofTheFile)] + (readsContents ? [(.content, texts?.inDocument)] : [])
        formats += sources.map { source, what in
            format(source.rawValue, what.map { text($0) } ?? "", of: field, on: day)
        }
        return CompletionKeyword(
            name: field.name, letter: letters[field.name] ?? "", formats: formats,
            what: texts.map { text($0.ofTheDate) } ?? "",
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

    private static let month = "month"
    /// The letter a period is mostly written with, as in folder templates (ADR 0100).
    private static let letters = ["quarter": "Q", "half": "H"]
    /// What a period is by the date it is of: the one in the name, the file's, or the one in
    /// the document.
    private struct PeriodTexts {
        let ofTheDate: String.LocalizationValue
        let ofTheFile: String.LocalizationValue
        let inDocument: String.LocalizationValue
    }

    private static var names: [String: PeriodTexts] {
        [
            "month": PeriodTexts(
                ofTheDate: "Month of {date}, else of the file",
                ofTheFile: "Month of the file, always",
                inDocument: "Month of the date in the document"),
            "quarter": PeriodTexts(
                ofTheDate: "Quarter of {date}, else of the file",
                ofTheFile: "Quarter of the file, always",
                inDocument: "Quarter of the date in the document"),
            "half": PeriodTexts(
                ofTheDate: "Half year of {date}, else of the file",
                ofTheFile: "Half year of the file, always",
                inDocument: "Half year of the date in the document"),
            "week": PeriodTexts(
                ofTheDate: "Week of {date}, else of the file",
                ofTheFile: "Week of the file, always",
                inDocument: "Week of the date in the document"),
        ]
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
        let content = NameTemplate.Field(name: "date", kind: .date, source: .content)
        return template?.names(
            from: [content.valueKey: date.value],
            context: .init(siblingNames: [], currentName: "", fileYear: day.year, date: date)
        ).first?.name
    }
}
