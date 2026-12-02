/// A series of a year, learned from the numbers that names give it in complete years
/// (ADR 0090): where it starts and ends, the numbers it skips, and how wide they are written.
enum SeriesLearner {
    /// A learned series: its `{seq:…}`, and whether it is a list that steps evenly, which
    /// comes before the fixed series of quarters, halves and months.
    struct Learned: Equatable {
        let field: String
        let stepsEvenly: Bool
    }

    /// The fewest numbers that show an even step: two show one step, which may be a
    /// missing file.
    private static let numbersForAStep = 3

    /// The series the numbers follow, or nil when nothing can be learned: no complete
    /// year, complete years that start or end apart, or a latest year beyond them. The
    /// latest year is the highest of `years`, or `latest` when that is higher.
    ///
    /// Precondition: `values` and `years` have the same count; `years[i]` is the year of
    /// `values[i]`.
    static func series(values: [String], years: [Int], latest: Int? = nil) -> Learned? {
        precondition(values.count == years.count, "values and years have the same count")
        let numbers = values.compactMap(Int.init)
        guard numbers.count == values.count, let highest = years.max() else { return nil }
        let latest = max(highest, latest ?? highest)
        var byYear: [Int: Set<Int>] = [:]
        for (number, year) in zip(numbers, years) { byYear[year, default: []].insert(number) }
        let complete = byYear.filter { $0.key < latest }.map(\.value)
        let latestNumbers = byYear[latest] ?? []
        guard let reference = complete.first,
            let first = reference.min(), let last = reference.max(), first < last,
            complete.allSatisfy({ $0.min() == first && $0.max() == last }),
            latestNumbers.allSatisfy({ (first...last).contains($0) })
        else { return nil }
        let stepsEvenly =
            stepsEvenly(reference) && complete.allSatisfy({ $0 == reference })
            && latestNumbers.isSubset(of: reference)
        let list =
            stepsEvenly
            || isList(reference, complete: complete, latest: latestNumbers)
        let written =
            list
            ? reference.sorted().map(String.init).joined(separator: ",")
            : first == 1 ? String(last) : "\(first)-\(last)"
        let width = writtenWidth(of: values)
        let widthText = width == String(last).count ? "" : ":\(width)"
        return Learned(field: "{seq:" + written + widthText + "}", stepsEvenly: stepsEvenly)
    }

    /// Whether the numbers rise by one step above 1, enough of them to show it.
    private static func stepsEvenly(_ numbers: Set<Int>) -> Bool {
        let sorted = numbers.sorted()
        guard sorted.count >= numbersForAStep else { return false }
        let steps = Set(zip(sorted.dropFirst(), sorted).map { $0 - $1 })
        return steps.count == 1 && (steps.first ?? 0) > 1
    }

    /// Whether the complete years skip numbers unevenly as a list does: all hold the same
    /// numbers, with gaps, and the latest none outside them. A gap shown only by one year may
    /// be a missing file, so it takes a second complete year, or a latest year that skips a
    /// gap below one of its numbers too.
    /// The gaps are read from the sorted numbers, not from every number between the
    /// smallest and the largest, which may lie billions apart.
    private static func isList(
        _ reference: Set<Int>, complete: [Set<Int>], latest: Set<Int>
    ) -> Bool {
        let sorted = reference.sorted()
        guard
            let firstGap = zip(sorted, sorted.dropFirst()).first(where: { $1 > $0 + 1 })
                .map({ $0.0 + 1 }),
            complete.allSatisfy({ $0 == reference }), latest.isSubset(of: reference)
        else { return false }
        let latestSkipsAGap = latest.contains { $0 > firstGap }
        return complete.count >= 2 || latestSkipsAGap
    }

    /// The width the names write their numbers in: that of the longest with a leading zero,
    /// else that of the shortest.
    private static func writtenWidth(of values: [String]) -> Int {
        let padded = values.filter { $0.count > 1 && $0.first == "0" }
        return padded.map(\.count).max() ?? values.map(\.count).min() ?? 1
    }
}
