import TreewiseCore

extension PatternRecognizer {
    /// A number of names of one shape, at `index`: a list learned from complete years that
    /// steps evenly, the quarter after a `Q`, the half after an `H`, the month after a year, a year before another number, when it varies or when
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
        if let fixed = fixedSeries(at: index, in: tokens, values: values, numbers: numbers) {
            return .field(fixed)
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

    /// The series that a letter or a year before the number fixes: a quarter after a `Q`,
    /// a half after an `H`, a month in two digits after a year.
    private static func fixedSeries(
        at index: Int, in tokens: [NameToken], values: [String], numbers: [Int]
    ) -> String? {
        if index > 0, tokens[index - 1] == .text("Q"), numbers.allSatisfy(quarters.contains) {
            return "{seq:4}"
        }
        if index > 0, tokens[index - 1] == .text("H"), numbers.allSatisfy(halves.contains) {
            return "{seq:2}"
        }
        if index > 1, case .number(let year) = tokens[index - 2],
            year.count == NameTokenizer.yearDigits,
            values.allSatisfy({ $0.count == 2 }), numbers.allSatisfy(months.contains)
        {
            return "{seq:12}"
        }
        return nil
    }

    /// The year of each name's number at `index`: the nearest year before it in the name,
    /// as a number or as the folder's name when that is its year, else the year of the
    /// name's folder; nil when a name has none.
    private static func yearsOf(_ names: [Named], before index: Int) -> [Int]? {
        var found: [Int] = []
        for name in names {
            let earlier = name.tokens.prefix(index).reversed().lazy.compactMap { token -> Int? in
                switch token {
                case .number(let text):
                    guard text.count == NameTokenizer.yearDigits, let year = Int(text),
                        years.contains(year)
                    else {
                        return nil
                    }
                    return year
                case .folder: return name.folderYear
                default: return nil
                }
            }
            guard let year = earlier.first ?? name.folderYear else { return nil }
            found.append(year)
        }
        return found
    }
}
