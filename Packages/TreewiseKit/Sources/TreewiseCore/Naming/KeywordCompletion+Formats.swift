/// The formats the keyword list offers after a keyword's colon (ADR 0156), each with what it
/// gives, so the list shows today's date in each.
extension CompletionFormat {
    /// The date formats offered, the standard one first.
    private static let dateFormats = [
        "yyyy-MM-dd", dotted, "yyyyMMdd", "dd-MM-yyyy", "yyyy-MM", "MMMM yyyy",
    ]
    /// Year, month and day with dots, in short and in full (ADR 0209).
    private static let dotted = "."
    private static let dottedInFull = "yyyy.MM.dd"
    /// The two-digit year's format.
    private static let twoDigitYear = "yy"

    /// A date's formats, written for `day` with month names in `language`.
    public static func dates(
        on day: FolderTemplateValues.Day, language: MonthNames.Language = .app
    ) -> [CompletionFormat] {
        dateFormats.compactMap { format in
            DateTemplate(format).map {
                CompletionFormat(
                    format, longForm: format == dotted ? dottedInFull : nil,
                    example: $0.write(
                        year: day.year, month: day.month, day: day.day, language: language))
            }
        }
    }

    /// A month's formats, which write only the month: number and name, number, name.
    public static func months(
        on day: FolderTemplateValues.Day, language: MonthNames.Language = .app
    ) -> [CompletionFormat] {
        ["MM MMMM", "MM", "MMMM"].compactMap { format in
            DateTemplate(format).map {
                CompletionFormat(
                    format,
                    example: $0.write(
                        year: day.year, month: day.month, day: day.day, language: language))
            }
        }
    }

    /// A year's formats, for `day`'s year: two digits, as `{year}` itself writes four.
    public static func years(on day: FolderTemplateValues.Day) -> [CompletionFormat] {
        [CompletionFormat(twoDigitYear, example: TwoDigitYear.write(day.year))]
    }

    /// A text's formats, its cases, each shown on `sample`.
    public static func cases(of sample: String) -> [CompletionFormat] {
        [NameTemplate.TextCase.lower, .upper, .title].map {
            CompletionFormat($0.rawValue, example: $0.apply(to: sample))
        }
    }

    /// A running number's formats: two digits and three, counting from 1, and counting on by
    /// a step (ADR 0182).
    public static let series = [
        CompletionFormat("01-", example: "01, 02, 03"),
        CompletionFormat("001-", example: "001, 002, 003"),
        CompletionFormat("+10", example: "10, 20, 30"),
    ]
}
