import Foundation

/// The periods a name is about, `{month}`, `{quarter}`, `{half}` and `{week}` with their
/// `{year}`, from the date and the names that are there (ADR 0207).
extension NameTemplate {
    /// A period field of a template with its move.
    private struct PeriodField: Hashable {
        let unit: CalendarPeriod.Unit
        let move: PeriodMove
    }

    /// A period read back from a name; without a year for a name that has none.
    private struct FoundPeriod {
        let year: Int?
        let number: Int
    }

    /// The most periods looked past for a free one.
    private static let mostPeriodsTried = 120

    /// The periods for a name to be made, the best first: that of the date, or the one to
    /// go on with; a second, free one when the first is there already. Nil for parts without
    /// a period.
    static func calendarPeriods(
        for parts: [Part], values: [String: Value], context: Context, fixed: [String: String]
    ) -> [Period]? {
        let fields = periodFields(in: parts)
        guard let first = fields.first else { return nil }
        let date = date(for: parts, values: values, context: context)
        let ofDate = date.flatMap { CalendarPeriod(first.unit, of: $0) }
        let there = foundPeriods(in: context.siblingNames, for: parts, fixed: fixed)
        var start: CalendarPeriod?
        var note: PeriodNote?
        if case .by(let count) = first.move {
            start = ofDate?.moved(by: count)
            if let start, isThere(start, among: there) { note = .alreadyThere }
        } else if let last = last(before: first.unit, there: there, parts: parts, context) {
            start = last.moved(by: 1)
        } else {
            start = ofDate
            note = .startedFromDate
        }
        guard let start else { return [Period()] }
        let usesDate = first.move != .next || note != nil
        let isFromFile = usesDate && date == context.date?.value
        let made = Period(
            year: start.year, usesFileYear: isFromFile,
            numbers: numbers(of: fields, first: start, movedBy: 0, date: date), note: note)
        guard note == .alreadyThere,
            let shift = (1...mostPeriodsTried).first(where: {
                !isThere(start.moved(by: $0), among: there)
            })
        else { return [made] }
        let free = start.moved(by: shift)
        return [
            made,
            Period(
                year: free.year, usesFileYear: isFromFile,
                numbers: numbers(of: fields, first: free, movedBy: shift, date: date)),
        ]
    }

    /// The number of each field by its key: that of `first` for the first, and for another
    /// its own from the date, moved along where it is the same kind of period.
    private static func numbers(
        of fields: [PeriodField], first: CalendarPeriod, movedBy shift: Int, date: Value?
    ) -> [String: Int] {
        fields.reduce(into: [:]) { numbers, field in
            var period: CalendarPeriod? = first
            if field != fields.first {
                var count = field.unit == first.unit ? shift : 0
                if case .by(let own) = field.move { count += own }
                period = date.flatMap { CalendarPeriod(field.unit, of: $0) }?.moved(by: count)
            }
            numbers[key(of: field.unit, move: field.move)] = period?.number
        }
    }

    /// The date a period is taken from: that the name itself has, else the one the module
    /// gives, else the file's.
    static func date(for parts: [Part], values: [String: Value], context: Context) -> Value? {
        let keys = fields(in: parts).filter { $0.kind == .date }.map(\.valueKey) + ["date"]
        for key in keys {
            if let value = values[key], case .date = value { return value }
        }
        return context.date?.value
    }

    /// Whether the template holds a period.
    static func holdsAPeriod(_ parts: [Part]) -> Bool {
        fields(in: parts).contains { $0.kind == .period }
    }

    /// Whether a `{year}` is moved itself where a period or `{seq}` in the same name says
    /// which year it is.
    static func movesAYearBesideAPeriod(_ parts: [Part]) -> Bool {
        let hasOwner = fields(in: parts).contains { $0.kind == .period || $0.kind == .sequence }
        return hasOwner
            && formats(in: parts).contains { if case .movedYear = $0 { true } else { false } }
    }

    /// The key a period's number is found under, as `month` or `month:-1`.
    static func key(of unit: CalendarPeriod.Unit, move: PeriodMove) -> String {
        unit.rawValue + (move.written.map { ":" + $0 } ?? "")
    }

    /// The last period to go on from: in this folder, else in the same one a year before.
    private static func last(
        before unit: CalendarPeriod.Unit, there: [FoundPeriod], parts: [Part], _ context: Context
    ) -> CalendarPeriod? {
        let year = context.folder.year ?? context.date?.year ?? 1
        let newest = { (found: [FoundPeriod], year: Int) in
            found.map { CalendarPeriod(unit: unit, year: $0.year ?? year, number: $0.number) }.max()
        }
        return newest(there, year)
            ?? newest(
                foundPeriods(
                    in: context.folder.namesYearBefore, for: parts,
                    fixed: context.folder.valuesYearBefore), year - 1)
    }

    private static func isThere(_ period: CalendarPeriod, among found: [FoundPeriod]) -> Bool {
        found.contains { $0.number == period.number && ($0.year ?? period.year) == period.year }
    }

    private static func foundPeriods(
        in names: [String], for parts: [Part], fixed: [String: String]
    ) -> [FoundPeriod] {
        guard !names.isEmpty else { return [] }
        let match = matcher(for: parts, fixed: fixed)
        return names.compactMap { name in
            guard let match = match(name),
                let range = Range(match.range(withName: periodGroup), in: name),
                let number = periodNumber(in: name[range])
            else { return nil }
            let year = Range(match.range(withName: yearGroup), in: name).flatMap {
                TwoDigitYear.read(name[$0])
            }
            return FoundPeriod(year: year, number: number)
        }
    }

    /// The number of a period as a name writes it: digits at its start, or a month's name.
    private static func periodNumber(in text: Substring) -> Int? {
        let start = text.drop { !$0.isLetter && !$0.isNumber }
        let digits = start.prefix(while: \.isNumber)
        return digits.isEmpty ? MonthNames.month(atStartOf: start)?.month : Int(digits)
    }

    private static func periodFields(in parts: [Part]) -> [PeriodField] {
        parts.flatMap { part -> [PeriodField] in
            switch part {
            case .field(let field, let format):
                guard field.kind == .period, let unit = CalendarPeriod.Unit(rawValue: field.name)
                else { return [] }
                guard case .period(_, let move) = format else {
                    return [PeriodField(unit: unit, move: .by(0))]
                }
                return [PeriodField(unit: unit, move: move)]
            case .optional(let inner), .choice(let inner): return periodFields(in: inner)
            case .alternatives(let all): return all.flatMap(periodFields(in:))
            case .text, .counter: return []
            }
        }
    }
}
