import Foundation

/// The next period of a series, for `{year}` and `{seq}` (ADR 0064).
extension NameTemplate {
    /// What `{year}` and `{seq}` are in a name to be made.
    struct Period: Hashable, Sendable {
        var year: Int?
        var seq: String?
        var usesFileYear = false
    }

    /// One name of a series, as read back.
    private struct Step {
        let year: Int?
        let seq: Int
        let width: Int
    }

    /// The period after the highest in the names that fit `parts`. Without a sequence,
    /// `{year}` is the year of the file's date; a series without names starts at 1; one at
    /// its end starts again, in the next year where the name has one, and leaves its number a
    /// gap where that would give a name that is there already.
    static func nextPeriod(for parts: [Part], context: Context, fixed: [String: String]) -> Period {
        let fields = fields(in: parts)
        let hasYear = fields.contains { $0.kind == .year && $0.source == nil }
        let fileYear = hasYear ? context.fileYear : nil
        guard let series = counterSeries(in: parts) else {
            return Period(year: fileYear, seq: nil, usesFileYear: fileYear != nil)
        }
        // Only names that fit count, so a number the series cannot give starts nothing.
        let match = matcher(for: parts, fixed: fixed)
        let steps = context.siblingNames.compactMap { step(in: $0, match: match) }
        guard let last = steps.max(by: { ($0.year ?? 0, $0.seq) < ($1.year ?? 0, $1.seq) }) else {
            return Period(
                year: fileYear, seq: padded(series.first, to: series.width),
                usesFileYear: fileYear != nil)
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
            year: year ?? fileYear, seq: padded(seq, to: width),
            usesFileYear: year == nil && fileYear != nil)
    }

    /// Whether the template continues a series: it holds a `{seq}`.
    public var continuesASeries: Bool { Self.counterSeries(in: parts) != nil }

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
            let seq = Int(name[seqRange])
        else { return nil }
        let year = Range(match.range(withName: yearGroup), in: name).flatMap {
            TwoDigitYear.read(name[$0])
        }
        return Step(year: year, seq: seq, width: name[seqRange].count)
    }

    private static func padded(_ number: Int, to width: Int) -> String {
        let digits = String(number)
        return String(repeating: "0", count: max(0, width - digits.count)) + digits
    }
}
