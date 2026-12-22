/// A series of a year, learned from the numbers that names give it in complete years
/// (ADR 0090, ADR 0193): where it starts, where it ends when two years show it, the numbers
/// it skips, and how wide they are written.
enum SeriesLearner {
    /// A learned series: its `{seq:…}`, and whether it steps evenly, which comes before the
    /// fixed series of quarters, halves and months.
    struct Learned: Equatable {
        let field: String
        let stepsEvenly: Bool
    }

    /// The fewest numbers that show an even step: two show one step, which may be a
    /// missing file.
    private static let numbersForAStep = 3
    /// The fewest complete years that show where a series ends: one that ends at a number
    /// may have ended there by chance (ADR 0193).
    private static let yearsForAnEnd = 2

    /// The series the numbers follow, or nil when nothing can be learned: no complete
    /// year, complete years that start apart, or a latest year below their start or past an
    /// end they show. The latest year is the highest of `years`, or `latest` when that is
    /// higher.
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
        let complete = byYear.filter { $0.key < latest }.sorted { $0.key < $1.key }.map(\.value)
        let latestNumbers = byYear[latest] ?? []
        guard let reference = complete.first, let first = reference.min(),
            complete.allSatisfy({ $0.min() == first }),
            latestNumbers.allSatisfy({ $0 >= first })
        else { return nil }
        let width = writtenWidth(of: values)
        let last = reference.max() ?? first
        let ends =
            complete.count >= yearsForAnEnd && first < last
            && complete.allSatisfy({ $0.max() == last })
        guard ends else {
            return withoutAnEnd(
                from: first, complete: complete, latest: latestNumbers, width: width)
        }
        guard latestNumbers.allSatisfy({ $0 <= last }) else { return nil }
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
        let widthText = width == String(last).count ? "" : ":\(width)"
        return Learned(field: "{seq:" + written + widthText + "}", stepsEvenly: stepsEvenly)
    }

    /// A series from `first` on, without an end: by the step every complete year rises by
    /// where they all step evenly by one above 1 and the latest year keeps to it (ADR 0182),
    /// else by one.
    private static func withoutAnEnd(
        from first: Int, complete: [Set<Int>], latest: Set<Int>, width: Int
    ) -> Learned {
        let widthText = width == 1 ? "" : ":\(width)"
        let steps = Set(complete.map { stepsEvenly($0) ? step(of: $0) : nil })
        if steps.count == 1, let step = steps.first ?? nil,
            latest.allSatisfy({ ($0 - first) % step == 0 })
        {
            let left = first % step
            let start = left == 0 && first > 0 ? "" : String(left)
            return Learned(field: "{seq:\(start)+\(step)" + widthText + "}", stepsEvenly: true)
        }
        let start = first == 1 && width == 1 ? "" : ":\(first)-"
        return Learned(field: "{seq" + start + widthText + "}", stepsEvenly: false)
    }

    /// The distance between the two lowest of `numbers`.
    private static func step(of numbers: Set<Int>) -> Int {
        let sorted = numbers.sorted()
        return sorted[1] - sorted[0]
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
