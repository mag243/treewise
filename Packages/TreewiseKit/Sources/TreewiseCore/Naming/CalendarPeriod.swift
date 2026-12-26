import Foundation

/// A month, quarter, half or week of a year, which a name says a file is about (ADR 0207).
struct CalendarPeriod: Hashable, Comparable, Sendable {
    /// The kinds of period, by the keyword each has in a pattern.
    enum Unit: String, Hashable, Sendable, CaseIterable {
        case month, quarter, half, week

        /// How many of them a year holds; nil for weeks, of which some years have one more.
        fileprivate var perYear: Int? {
            switch self {
            case .month: 12
            case .quarter: 4
            case .half: 2
            case .week: nil
            }
        }

        /// The number of digits it is written in.
        var width: Int { self == .month || self == .week ? 2 : 1 }

        /// A regular expression for its numbers, with a leading zero or without.
        var pattern: String {
            switch self {
            case .month: "(?:0?[1-9]|1[0-2])"
            case .quarter: "[1-4]"
            case .half: "[12]"
            case .week: "(?:0?[1-9]|[1-4][0-9]|5[0-3])"
            }
        }
    }

    private static let monthsPerYear = 12
    private static let daysPerWeek = 7
    /// Monday, the first day of a week of ISO 8601.
    private static let monday = 2
    private static let weeks: Calendar = {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = .gmt
        return calendar
    }()

    let unit: Unit
    /// Its year; for a week the year the week counts in, which is another than that of its
    /// days around New Year (ISO 8601).
    let year: Int
    /// Its number in the year, from 1.
    let number: Int

    init(unit: Unit, year: Int, number: Int) {
        self.unit = unit
        self.year = year
        self.number = number
    }

    /// The period a day is in; nil for a value that is no real day.
    init?(_ unit: Unit, of date: NameTemplate.Value) {
        guard case .date(let year, let month, let day) = date, date.isWellFormed else { return nil }
        guard let perYear = unit.perYear else {
            let parts = DateComponents(year: year, month: month, day: day)
            guard let day = Self.weeks.date(from: parts) else { return nil }
            self = Self.week(of: day)
            return
        }
        let number = (month - 1) / (Self.monthsPerYear / perYear) + 1
        self.init(unit: unit, year: year, number: number)
    }

    static func < (one: CalendarPeriod, other: CalendarPeriod) -> Bool {
        (one.year, one.number) < (other.year, other.number)
    }

    /// The period this many later, or earlier for a count below 0, over the ends of years.
    func moved(by count: Int) -> CalendarPeriod {
        guard let perYear = unit.perYear else {
            guard let start = monday,
                let moved = Self.weeks.date(
                    byAdding: .day, value: count * Self.daysPerWeek, to: start)
            else { return self }
            return Self.week(of: moved)
        }
        let index = year * perYear + number - 1 + count
        return CalendarPeriod(unit: unit, year: index / perYear, number: index % perYear + 1)
    }

    /// How many periods this one is after `other`, below 0 for one before it; nil for
    /// another kind of period.
    func distance(from other: CalendarPeriod) -> Int? {
        guard unit == other.unit else { return nil }
        guard let perYear = unit.perYear else {
            guard let start = other.monday, let end = monday else { return nil }
            return Self.weeks.dateComponents([.day], from: start, to: end).day.map {
                $0 / Self.daysPerWeek
            }
        }
        return (year - other.year) * perYear + number - other.number
    }

    /// The first day of a week.
    private var monday: Date? {
        Self.weeks.date(
            from: DateComponents(
                weekday: Self.monday, weekOfYear: number, yearForWeekOfYear: year))
    }

    private static func week(of day: Date) -> CalendarPeriod {
        let parts = weeks.dateComponents([.yearForWeekOfYear, .weekOfYear], from: day)
        return CalendarPeriod(
            unit: .week, year: parts.yearForWeekOfYear ?? 0, number: parts.weekOfYear ?? 1)
    }
}
