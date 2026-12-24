import Foundation

/// When an item was last changed, as a search can ask for it (ADR 0202).
public enum SearchDate: String, Sendable, CaseIterable {
    case today, yesterday, thisWeek, lastWeek, thisMonth, lastMonth, thisYear, lastYear

    /// The time this means at `now`, its end not part of it; `nil` where the calendar has
    /// none.
    func interval(at now: Date, in calendar: Calendar) -> DateInterval? {
        let (unit, isPast): (Calendar.Component, Bool) =
            switch self {
            case .today: (.day, false)
            case .yesterday: (.day, true)
            case .thisWeek: (.weekOfYear, false)
            case .lastWeek: (.weekOfYear, true)
            case .thisMonth: (.month, false)
            case .lastMonth: (.month, true)
            case .thisYear: (.year, false)
            case .lastYear: (.year, true)
            }
        guard isPast else { return calendar.dateInterval(of: unit, for: now) }
        return calendar.date(byAdding: unit, value: -1, to: now)
            .flatMap { calendar.dateInterval(of: unit, for: $0) }
    }
}
