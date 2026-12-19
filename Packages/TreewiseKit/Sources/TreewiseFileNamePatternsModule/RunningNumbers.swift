import TreewiseCore

/// Whether numbers are a series: the next numbers at a fixed distance, and not numbers of
/// another kind, as those of invoices (ADR 0067).
enum RunningNumbers {
    /// The share of the numbers from the lowest to the highest, by their step, that are
    /// there at the least: with fewer, the numbers do not count on.
    static let minimumShare = (numerator: 1, denominator: 2)
    /// The fewest numbers that show a step other than one.
    private static let fewestForAStep = 3

    /// The fewest numbers that show a step to write in the pattern where one is gone, or
    /// where the step is `ambiguousStep` (ADR 0182).
    static let fewestForAWrittenStep = 5
    /// The fewest that show it where none is gone: they cannot be what is left of a series
    /// by one, of which less than `minimumShare` would be there.
    static let fewestForAWrittenStepInARow = 3
    /// The step of numbers that may as well be what is left of a series by one, as `2, 4, 6`.
    private static let ambiguousStep = 2

    /// The series `numbers` are, as a pattern writes it, or nil when they do not count on:
    /// `{seq}`, with the step where it is above one, every number is on it and enough
    /// numbers show it, as `{seq:+10}` or, from 15 by tens, `{seq:5+10}` (ADR 0182). The
    /// first number written is what a number leaves when divided by the step, so a lower
    /// number fits too. With a number off the step, or with too few numbers, the series is
    /// a plain one, which every name there fits.
    static func field(for numbers: [Int]) -> String? {
        guard countOn(numbers) else { return nil }
        let sorted = Set(numbers).sorted()
        let distances = zip(sorted, sorted.dropFirst()).map { $1 - $0 }
        guard let step = distances.min(), let lowest = sorted.first, step > 1,
            distances.allSatisfy({ $0 % step == 0 })
        else { return plain }
        let inARow = step != ambiguousStep && distances.allSatisfy { $0 == step }
        let fewest = inARow ? fewestForAWrittenStepInARow : fewestForAWrittenStep
        guard sorted.count >= fewest else { return plain }
        let left = lowest % step
        let first = left == 0 && lowest > 0 ? "" : String(left)
        return "{seq:\(first)+\(step)}"
    }

    /// A series that counts on by one.
    static let plain = "{seq}"

    /// Whether `numbers` count on by one fixed step, the smallest distance between two of
    /// them. They do when every distance is that step or a multiple of it, where numbers
    /// in between are gone, and at least `minimumShare` of them are there; and when four
    /// in five of them, and at least three, follow another at that step, so a number far
    /// off ends no series (`PatternFit.isFixedText`). Two numbers do only when they follow
    /// each other.
    static func countOn(_ numbers: [Int]) -> Bool {
        let sorted = Set(numbers).sorted()
        let distances = zip(sorted, sorted.dropFirst()).map { $1 - $0 }
        guard let step = distances.min(), let lowest = sorted.first, let highest = sorted.last
        else { return false }
        guard sorted.count >= fewestForAStep else { return step == 1 }
        let following = sorted.indices.count { index in
            (index > 0 && distances[index - 1] == step)
                || (index < distances.count && distances[index] == step)
        }
        if PatternFit.isFixedText(fits: following, of: sorted.count) { return true }
        guard distances.allSatisfy({ $0 % step == 0 }) else { return false }
        let places = (highest - lowest) / step + 1
        return sorted.count * minimumShare.denominator >= places * minimumShare.numerator
    }
}
