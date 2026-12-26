import Foundation

/// What the app says of a period in a name pattern, one text per kind so each can be
/// translated as a whole (ADR 0207).
struct PeriodText {
    /// It is of the date in the name, else of the file's.
    let ofTheDate: String
    /// It is of the file's date, whatever date is in the name.
    let ofTheFile: String
    /// It is of the date an add-on read in the document.
    let inDocument: String
    /// The one before that of the date.
    let before: String
    /// The one after that of the date.
    let after: String
    /// The one after the last in the folder.
    let next: String
    /// A file in the folder has it.
    let alreadyThere: String
    /// The folder has none to go on from.
    let noneBefore: String

    /// The texts of the period with this keyword, or nil when it is none.
    static func of(_ keyword: String) -> PeriodText? {
        switch keyword {
        case "month": month
        case "quarter": quarter
        case "half": half
        case "week": week
        default: nil
        }
    }

    private static func text(_ key: String.LocalizationValue) -> String {
        String(localized: key, bundle: .module)
    }

    private static var month: PeriodText {
        PeriodText(
            ofTheDate: text("Month of {date}, else of the file"),
            ofTheFile: text("Month of the file, always"),
            inDocument: text("Month of the date in the document"),
            before: text("The month before"), after: text("The month after"),
            next: text("The month after the last one in this folder"),
            alreadyThere: text("There is already a file for this month here, check it"),
            noneBefore: text("No earlier month found, check the month"))
    }

    private static var quarter: PeriodText {
        PeriodText(
            ofTheDate: text("Quarter of {date}, else of the file"),
            ofTheFile: text("Quarter of the file, always"),
            inDocument: text("Quarter of the date in the document"),
            before: text("The quarter before"), after: text("The quarter after"),
            next: text("The quarter after the last one in this folder"),
            alreadyThere: text("There is already a file for this quarter here, check it"),
            noneBefore: text("No earlier quarter found, check the quarter"))
    }

    private static var half: PeriodText {
        PeriodText(
            ofTheDate: text("Half year of {date}, else of the file"),
            ofTheFile: text("Half year of the file, always"),
            inDocument: text("Half year of the date in the document"),
            before: text("The half year before"), after: text("The half year after"),
            next: text("The half year after the last one in this folder"),
            alreadyThere: text("There is already a file for this half year here, check it"),
            noneBefore: text("No earlier half year found, check the half year"))
    }

    private static var week: PeriodText {
        PeriodText(
            ofTheDate: text("Week of {date}, else of the file"),
            ofTheFile: text("Week of the file, always"),
            inDocument: text("Week of the date in the document"),
            before: text("The week before"), after: text("The week after"),
            next: text("The week after the last one in this folder"),
            alreadyThere: text("There is already a file for this week here, check it"),
            noneBefore: text("No earlier week found, check the week"))
    }
}
