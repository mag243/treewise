/// The keyword for the periods a folder's names say they are about, with their distance from
/// the dates in the names (ADR 0207).
public enum PeriodLearner {
    /// A period in a name.
    public struct Found: Hashable, Sendable {
        /// The date in the name, or nil without one.
        public let date: NameTemplate.Value?
        /// The period's year, or nil when the name does not say it.
        public let year: Int?
        /// The period's number in its year.
        public let number: Int

        /// Creates a found period.
        public init(date: NameTemplate.Value?, year: Int?, number: Int) {
            self.date = date
            self.year = year
            self.number = number
        }
    }

    /// The field a pattern gets for periods of the kind `name`, as `month`: with their
    /// distance when at least three names and four in five have the same, as `{month:-1}`,
    /// else with `next`. Nil when `name` is no period.
    public static func field(_ name: String, for found: [Found]) -> String? {
        guard let unit = CalendarPeriod.Unit(rawValue: name) else { return nil }
        let distances = found.compactMap { distance(of: $0, unit) }
        let counts = Dictionary(distances.map { ($0, 1) }, uniquingKeysWith: +)
        let regular = counts.first { PatternFit.isFixedText(fits: $0.value, of: found.count) }
        let move = regular.map { NameTemplate.PeriodMove.by($0.key) } ?? .next
        let field = NameTemplate.Field(name: unit.rawValue, kind: .period)
        return "{" + NameTemplate.key(of: field, format: .period(nil, move)) + "}"
    }

    /// How far a period is from that of its date. Without a year it is the nearest one of
    /// that number, the earlier of two as near.
    private static func distance(of found: Found, _ unit: CalendarPeriod.Unit) -> Int? {
        guard let ofDate = found.date.flatMap({ CalendarPeriod(unit, of: $0) }) else { return nil }
        let years = found.year.map { $0...$0 } ?? (ofDate.year - 1)...(ofDate.year + 1)
        return years.compactMap {
            CalendarPeriod(unit: unit, year: $0, number: found.number).distance(from: ofDate)
        }.min { (abs($0), $0) < (abs($1), $1) }
    }
}
