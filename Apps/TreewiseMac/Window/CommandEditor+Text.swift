import AppKit
import TreewiseCore

/// The words and colours of the command editor (ADR 0155).
extension CommandEditor {
    /// A keyword Insert Keyword offers, and its title in the menu.
    private struct Keyword {
        let token: String
        let title: String.LocalizationValue
    }

    private static let keywords = [
        Keyword(token: "{folder}", title: "Folder’s Name"),
        Keyword(token: "{folder:path}", title: "Folder’s Path"),
        Keyword(token: "{selection}", title: "Selected Items’ Names"),
        Keyword(token: "{selection:path}", title: "Selected Items’ Paths"),
        Keyword(token: "{repo}", title: "Repository’s Name"),
        Keyword(token: "{repo:path}", title: "Repository’s Path"),
        Keyword(token: "{date}", title: "Date"),
        Keyword(token: "{year}", title: "Year"),
    ]

    /// The colour of each kind of keyword, from the palette of the patterns' fields.
    private static func tint(of kind: CommandText.Mark.Kind) -> ColoredRange.Tint {
        switch kind {
        case .folder: .field(0)
        case .selection: .field(1)
        case .repository: .field(2)
        case .date: .field(3)
        case .problem: .dateToCheck
        }
    }

    /// The keywords in a command's text, each in its colour.
    static func marks(in text: String) -> [ColoredRange] {
        CommandText(text).marks.map {
            ColoredRange(range: NSRange($0.range, in: text), tint: tint(of: $0.kind))
        }
    }

    /// Insert Keyword, a pull-down whose keywords go where the cursor is in the command.
    func makeInsertKeyword(in popUp: NSPopUpButton, insert: @escaping (String) -> Void) {
        popUp.addItem(withTitle: String(localized: "Insert Keyword"))
        for keyword in Self.keywords {
            let item = ClosureMenuItem(String(localized: keyword.title)) { insert(keyword.token) }
            item.toolTip = keyword.token
            popUp.menu?.addItem(item)
        }
        popUp.setAccessibilityLabel(String(localized: "Insert Keyword"))
    }

    /// What is wrong with a command's text.
    static func text(for problem: CommandText.Problem) -> String {
        switch problem {
        case .unknownKeyword(let written):
            String(localized: "\(written) isn’t a keyword. Choose one from Insert Keyword.")
        case .invalidFormat(let written):
            String(localized: "\(written) doesn’t take this format.")
        case .keywordInQuotes(let written):
            String(localized: "Treewise quotes \(written) itself. Take away the quotes around it.")
        case .unclosedQuote:
            String(localized: "A quote isn’t closed.")
        }
    }

    /// What is wrong with a command's scope.
    static func text(for problem: CommandScope.Problem) -> String {
        switch problem {
        case .nothingTicked:
            String(localized: "Check Folders, Files or both, or the command shows nowhere.")
        case .emptyPattern:
            String(localized: "A name pattern is empty. Use * for every name.")
        }
    }
}
