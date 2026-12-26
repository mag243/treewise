import Foundation

/// The periods a name is about, `{month}`, `{quarter}`, `{half}` and `{week}` with their
/// `{year}`, from a date and the names that are there (ADR 0207).
extension NameTemplate {
    /// A period field of a template with its move.
    private struct PeriodField: Hashable {
        let unit: CalendarPeriod.Unit
        let move: PeriodMove
        /// The date it is of, when the template says so.
        let source: Field.Source?
        /// The key its number is found under.
        let key: String
    }

    /// The dates a name's periods can be of.
    private struct PeriodDates {
        /// The date of a period without a source: the one written in the same name, open
        /// when that is, else the file's.
        let own: Value?
        let content: Value?
        let file: Value?

        func date(for field: PeriodField) -> Value? {
            switch field.source {
            case nil: own
            case .content: content
            case .file: file
            }
        }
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
        let dates = periodDates(for: parts, values: values, context: context)
        let date = dates.date(for: first)
        let ofDate = date.flatMap { CalendarPeriod(first.unit, of: $0) }
        let there = foundPeriods(in: context.siblingNames, for: parts, fixed: fixed)
        var start: CalendarPeriod?
        var note: PeriodNote?
        if case .by(let count) = first.move {
            start = ofDate?.moved(by: count)
            if let start, isThere(start, among: there) { note = .alreadyThere(first.unit.rawValue) }
        } else if let last = last(before: first.unit, there: there, parts: parts, context) {
            start = last.moved(by: 1)
        } else {
            start = ofDate
            note = .startedFromDate(first.unit.rawValue)
        }
        guard let start else { return [Period()] }
        let usesDate = first.move != .next || note != nil
        let isFromFile = usesDate && date != nil && date == dates.file
        let made = Period(
            year: start.year, usesFileYear: isFromFile,
            numbers: numbers(of: fields, first: start, movedBy: 0, dates: dates), note: note)
        guard case .alreadyThere = note,
            let shift = (1...mostPeriodsTried).first(where: {
                !isThere(start.moved(by: $0), among: there)
            })
        else { return [made] }
        let free = start.moved(by: shift)
        return [
            made,
            Period(
                year: free.year, usesFileYear: isFromFile,
                numbers: numbers(of: fields, first: free, movedBy: shift, dates: dates)),
        ]
    }

    /// The number of each field by its key: that of `first` for the first, and for another
    /// its own from the date, moved along where it is the same kind of period.
    private static func numbers(
        of fields: [PeriodField], first: CalendarPeriod, movedBy shift: Int, dates: PeriodDates
    ) -> [String: Int] {
        fields.reduce(into: [:]) { numbers, field in
            var period: CalendarPeriod? = first
            if field != fields.first {
                var count = field.unit == first.unit ? shift : 0
                if case .by(let own) = field.move { count += own }
                period = dates.date(for: field)
                    .flatMap { CalendarPeriod(field.unit, of: $0) }?.moved(by: count)
            }
            numbers[field.key] = period?.number
        }
    }

    private static func periodDates(
        for parts: [Part], values: [String: Value], context: Context
    ) -> PeriodDates {
        let file = context.date?.value
        let content = Field(name: Field.dateName, kind: .date, source: .content)
        return PeriodDates(
            own: parts.lazy.compactMap { writtenDate(in: $0, values: values) }.first ?? file,
            content: values[content.valueKey], file: file)
    }

    /// The date this part writes in a name: nil when it writes none, as an optional part
    /// that falls away, and nil within when it leaves its date open.
    private static func writtenDate(in part: Part, values: [String: Value]) -> Value?? {
        switch part {
        case .field(let field, let format):
            guard field.kind == .date else { return nil }
            let value = values[field.valueKey]
            return .some(write(value, for: field, format: format) == nil ? nil : value)
        case .choice(let inner):
            // Only the first with a value is written.
            return inner.first { gapKeys(in: [$0], values: values).isEmpty }
                .flatMap { writtenDate(in: $0, values: values) }
        case .optional(let inner):
            let isWritten = fields(in: inner).allSatisfy {
                $0.isSuppliedByTreewise || values[$0.valueKey] != nil
            }
            guard isWritten else { return nil }
            return inner.lazy.compactMap { writtenDate(in: $0, values: values) }.first
        case .alternatives, .counter, .text: return nil
        }
    }

    /// Whether the template holds a period.
    static func holdsAPeriod(_ parts: [Part]) -> Bool {
        fields(in: parts).contains { $0.kind == .period }
    }

    /// What is wrong where a `{year}` is moved itself while a period or `{seq}` in the same
    /// name says which year it is; nil when nothing is.
    static func movedYearProblem(in parts: [Part]) -> Problem? {
        let moves = formats(in: parts).compactMap { format -> String? in
            guard case .movedYear(let count, _) = format else { return nil }
            return PeriodMove.by(count).written
        }
        guard let move = moves.first else { return nil }
        if let period = periodFields(in: parts).first {
            return period.move == .by(0)
                ? .movedYear(move: move, besidePeriod: period.key) : .movedYearBeside(period.key)
        }
        let hasSeries = fields(in: parts).contains { $0.kind == .sequence }
        return hasSeries ? .movedYearBeside(Field.seq.name) : nil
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
                var move = PeriodMove.by(0)
                if case .period(_, let written) = format { move = written }
                return [
                    PeriodField(
                        unit: unit, move: move, source: field.source,
                        key: key(of: field, format: format))
                ]
            case .optional(let inner), .choice(let inner): return periodFields(in: inner)
            case .alternatives(let all): return all.flatMap(periodFields(in:))
            case .text, .counter: return []
            }
        }
    }
}
