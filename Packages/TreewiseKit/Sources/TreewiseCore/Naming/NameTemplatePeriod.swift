import Foundation

/// The next period of a series, for `{year}` and `{seq}` (ADR 0064).
extension NameTemplate {
    /// What `{year}` and `{seq}` are in a name to be made.
    struct Period: Hashable, Sendable {
        var year: Int?
        var seq: String?
        var usesFileYear = false
        /// The numbers of the calendar's periods, by the keys of their fields (ADR 0207).
        var numbers: [String: Int] = [:]
        var note: PeriodNote?
    }

    /// One name of a series, as read back.
    private struct Step {
        let year: Int?
        let seq: Int
        let width: Int
    }

    /// The period after the highest in the names that fit `parts`. Without a sequence,
    /// `{year}` is the year of the folder, else of the file's date; a series without names starts at 1; one at
    /// its end starts again, in the next year where the name has one, and leaves its number a
    /// gap where that would give a name that is there already.
    static func nextPeriod(for parts: [Part], context: Context, fixed: [String: String]) -> Period {
        let fields = fields(in: parts)
        let hasYear = fields.contains { $0.kind == .year && $0.source == nil }
        let ownYear = hasYear ? context.folder.year ?? context.fileYear : nil
        let isFileYear = ownYear != nil && context.folder.year == nil
        guard let series = counterSeries(in: parts) else {
            return Period(year: ownYear, seq: nil, usesFileYear: isFileYear)
        }
        // Only names that fit count, so a number the series cannot give starts nothing.
        let match = matcher(for: parts, fixed: fixed)
        let steps = context.siblingNames.compactMap { step(in: $0, match: match) }
        guard let last = steps.max(by: { ($0.year ?? 0, $0.seq) < ($1.year ?? 0, $1.seq) }) else {
            return Period(
                year: ownYear, seq: padded(series.first, to: series.width),
                usesFileYear: isFileYear)
        }
        let following = series.number(after: last.seq)
        let seq = following ?? series.first
        // Without a year in the name, a series that starts again where its first number is
        // there already would give a name that is taken: the number is left a gap.
        if following == nil, !hasYear, steps.contains(where: { $0.seq == seq }) {
            return Period(year: nil, seq: nil)
        }
        // After its last number a series starts again, in the next year.
        let year = following == nil ? last.year.map { $0 + 1 } : last.year
        // A width written in the pattern wins over that of the names there (ADR 0089).
        let width = series.writtenWidth ?? last.width
        guard hasYear else { return Period(year: nil, seq: padded(seq, to: width)) }
        return Period(
            year: year ?? ownYear, seq: padded(seq, to: width),
            usesFileYear: year == nil && isFileYear)
    }

    /// Whether the names in the folder say what comes next: the template holds a `{seq}` or
    /// a period.
    public var continuesASeries: Bool {
        Self.counterSeries(in: parts) != nil || Self.holdsAPeriod(parts)
    }

    /// Whether a name, without its extension, can count in the template's series: one that
    /// does not fit any of its parts changes nothing of the period that comes next. The
    /// expressions are compiled once, for many names.
    public func countsInSeries(fixed: [String: String] = [:]) -> (String) -> Bool {
        let matchers = variants.map { Self.matcher(for: $0.parts, fixed: fixed) }
        return { name in matchers.contains { $0(name) != nil } }
    }

    /// The series of the first `{seq}`, or nil without one.
    private static func counterSeries(in parts: [Part]) -> Series? {
        for part in parts {
            switch part {
            case .counter(let series):
                return series
            case .optional(let inner), .choice(let inner):
                if let found = counterSeries(in: inner) { return found }
            case .alternatives(let all):
                if let found = all.lazy.compactMap(counterSeries(in:)).first { return found }
            case .text, .field:
                continue
            }
        }
        return nil
    }

    private static func step(in name: String, match: (String) -> NSTextCheckingResult?)
        -> Step?
    {
        guard let match = match(name),
            let seqRange = Range(match.range(withName: seqGroup), in: name),
            name[seqRange].count <= mostSeriesDigits, let seq = Int(name[seqRange])
        else { return nil }
        let year = Range(match.range(withName: yearGroup), in: name).flatMap {
            TwoDigitYear.read(name[$0])
        }
        return Step(year: year, seq: seq, width: name[seqRange].count)
    }

    static func padded(_ number: Int, to width: Int) -> String {
        let digits = String(number)
        return String(repeating: "0", count: max(0, width - digits.count)) + digits
    }
}
