/// A command with its keywords filled in, each value quoted for the shell (ADR 0155).
extension CommandText {
    /// The command to run with `values`; nil when it has a problem, or takes the selection
    /// or the repository and `values` hold none.
    public func filled(with values: CommandValues) -> String? {
        guard problem == nil else { return nil }
        var command = ""
        for piece in pieces {
            switch piece {
            case .text(let text): command += text
            case .keyword(let keyword):
                guard let value = Self.value(of: keyword, in: values) else { return nil }
                command += value
            }
        }
        return command
    }

    /// The value of `keyword`, quoted, or nil when `values` hold none.
    private static func value(of keyword: Keyword, in values: CommandValues) -> String? {
        switch keyword {
        case .folder(let path):
            return ShellQuote.word(path ? values.folder : name(of: values.folder))
        case .selection(let path):
            guard !values.selection.isEmpty else { return nil }
            return values.selection.map { ShellQuote.word(path ? $0 : itemName(of: $0)) }
                .joined(separator: " ")
        case .repository(let path):
            guard let repository = values.repository else { return nil }
            return ShellQuote.word(path ? repository : name(of: repository))
        case .date(let template):
            let day = values.day
            return ShellQuote.word(
                template.write(
                    year: day.year, month: day.month, day: day.day, language: values.language))
        case .year(let twoDigits):
            return twoDigits ? TwoDigitYear.write(values.day.year) : String(values.day.year)
        }
    }

    /// The last part of a path; the path itself when it has none, as `/`.
    private static func name(of path: String) -> String {
        path.split(separator: "/").last.map(String.init) ?? path
    }

    /// A selected item's name, written as in the folder it runs in when it starts with `-`,
    /// so a program does not take it for an option.
    private static func itemName(of path: String) -> String {
        let name = name(of: path)
        return name.hasPrefix("-") ? "./" + name : name
    }
}
