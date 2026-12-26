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
        guard let texts = PeriodText.of(field.name) else {
            return CompletionKeyword(name: field.name, what: "")
        }
        var formats = [
            format(before, texts.before, of: field, on: day),
            format(after, texts.after, of: field, on: day),
            CompletionFormat(next, what: texts.next),
        ]
        if field.name == CompletionKeywords.month {
            formats += [monthsName, monthsName + ":" + before].map {
                format($0, "", of: field, on: day)
            }
        }
        let sources: [(NameTemplate.Field.Source, String)] =
            [(.file, texts.ofTheFile)] + (readsContents ? [(.content, texts.inDocument)] : [])
        formats += sources.map { source, what in
            CompletionFormat(
                source.shortForm, longForm: source.rawValue, what: what,
                example: example("{\(field.name):\(source.rawValue)}", on: day))
        }
        return CompletionKeyword(
            name: field.name, letter: letters[field.name] ?? "", formats: formats,
            what: texts.ofTheDate,
            example: example("{\(field.name)}", on: day),
            sourcedNames: sources.flatMap { source, _ in
                source.writtenForms.map { "\(field.name):\($0)" }
            })
    }

    /// `{year}` in a name pattern, which can be moved where it stands on its own.
    static func movableYear(on day: FolderTemplateValues.Day) -> CompletionKeyword {
        CompletionKeyword(
            name: NameTemplate.Field.year.name,
            formats: CompletionFormat.years(on: day) + [
                format(before, text("The year before"), of: .year, on: day)
            ], what: text("Year"))
    }

    private static let month = "month"
    /// The letter a period is mostly written with, as in folder templates (ADR 0100).
    private static let letters = ["quarter": "Q", "half": "H"]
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
