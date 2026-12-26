import TreewiseCore

extension PatternRecognizer {
    /// A number of names of one shape, at `index`: a list learned from complete years that
    /// steps evenly, a period of the year (`period`), a year before another number, when it varies or when
    /// it is the year of its folder, a series learned from complete years, a running number
    /// when it varies and the numbers count on, with their step (`RunningNumbers`), part of
    /// the text when they do not, else fixed (ADR 0067, ADR 0090, ADR 0182). `thisYear` is the year of the folder
    /// when it is one of a year: the latest, even before it holds a name. With `apart`,
    /// every number that varies is a running number that counts on by one.
    static func number(
        at index: Int, in names: [Named], values: [String], thisYear: Int?, apart: Bool
    ) -> Piece {
        let tokens = names[0].tokens
        let numbers = values.compactMap(Int.init)
        let varies = Set(values).count > 1
        let isYear =
            values.allSatisfy { $0.count == NameTokenizer.yearDigits }
            && numbers.allSatisfy(years.contains)
        let learned =
            varies
            ? yearsOf(names, before: index).flatMap {
                SeriesLearner.series(values: values, years: $0, latest: thisYear)
            } : nil
        if let learned, learned.stepsEvenly, !isYear { return .field(learned.field) }
        if let period = period(at: index, in: names, values: values, numbers: numbers) {
            return .field(period)
        }
        let laterNumber = tokens.dropFirst(index + 1).contains {
            if case .number = $0 { true } else { false }
        }
        let isFoldersYear = zip(numbers, names).allSatisfy { $1.folderYear == $0 }
        if isYear, varies || laterNumber || (isFoldersYear && numbers.count == names.count) {
            return .field("{year}")
        }
        guard varies else { return .literal(values[0]) }
        if let learned { return .field(learned.field) }
        if apart { return .field(RunningNumbers.plain) }
        return .field(RunningNumbers.field(for: numbers) ?? "{text}")
    }

    /// The period that a letter or a year before the number tells (ADR 0207): a quarter
    /// after a `Q`, a half after an `H`, a week in two digits after a `W`, a month in two
    /// digits after a year; with its distance from the date in the names.
    private static func period(
        at index: Int, in names: [Named], values: [String], numbers: [Int]
    ) -> String? {
        let tokens = names[0].tokens
        let inTwoDigits = values.allSatisfy { $0.count == 2 }
        var kind: String?
        let letters = Set(names.map { index > 0 ? lastWord(of: $0.tokens[index - 1]) : nil })
        if letters == ["Q"], numbers.allSatisfy(quarters.contains) { kind = "quarter" }
        if letters == ["H"], numbers.allSatisfy(halves.contains) { kind = "half" }
        if letters == ["W"], inTwoDigits, numbers.allSatisfy(weeks.contains) { kind = "week" }
        if index > 1, case .number(let year) = tokens[index - 2],
            year.count == NameTokenizer.yearDigits, inTwoDigits,
            numbers.allSatisfy(months.contains)
        {
            kind = "month"
        }
        guard let kind, numbers.count == names.count else { return nil }
        let found = zip(names, numbers).map { name, number in
            PeriodLearner.Found(
                date: date(in: name), year: writtenYear(in: name, near: index), number: number)
        }
        return PeriodLearner.field(kind, for: found)
    }

    /// The last word of a text, as `Q` of `VAT Q`.
    private static func lastWord(of token: NameToken) -> Substring? {
        guard case .text(let text) = token else { return nil }
        return text.split(separator: " ").last
    }

    private static func date(in name: Named) -> NameTemplate.Value? {
        name.tokens.lazy.compactMap { token -> NameTemplate.Value? in
            guard case .date(_, let text) = token else { return nil }
            return NameTokenizer.value(ofDate: text)
        }.first
    }

    /// The year a name writes for its number at `index`: the nearest one before it, else the
    /// first one after it, or the folder's name when that is its year.
    private static func writtenYear(in name: Named, near index: Int) -> Int? {
        let before = name.tokens.prefix(index).reversed().lazy.compactMap { year($0, in: name) }
        let after = name.tokens.dropFirst(index + 1).lazy.compactMap { year($0, in: name) }
        return before.first ?? after.first
    }

    private static func year(_ token: NameToken, in name: Named) -> Int? {
        switch token {
        case .number(let text):
            guard text.count == NameTokenizer.yearDigits, let year = Int(text),
                years.contains(year)
            else { return nil }
            return year
        case .folder: return name.folderYear
        default: return nil
        }
    }

    /// The year of each name's number at `index`: the nearest year before it in the name,
    /// as a number or as the folder's name when that is its year, else the year of the
    /// name's folder; nil when a name has none.
    private static func yearsOf(_ names: [Named], before index: Int) -> [Int]? {
        var found: [Int] = []
        for name in names {
            let earlier = name.tokens.prefix(index).reversed().lazy.compactMap {
                year($0, in: name)
            }
            guard let year = earlier.first ?? name.folderYear else { return nil }
            found.append(year)
        }
        return found
    }
}
