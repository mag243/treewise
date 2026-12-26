extension NameTemplate {
    /// Which period a field gives, after its format: `-1`, `+1` or `next` (ADR 0207).
    enum PeriodMove: Hashable, Sendable {
        /// That of the date, or this many later, or earlier below 0.
        case by(Int)
        /// The one after the last in the folder, else in the same folder a year before.
        case next

        private static let nextWord = "next"
        /// The most digits of a move, well over a week's hundred years.
        private static let mostDigits = 3

        /// `next`, or a sign and a number from 1.
        init?(_ text: some StringProtocol) {
            if text == Self.nextWord {
                self = .next
                return
            }
            let digits = text.dropFirst()
            guard let sign = text.first, sign == "-" || sign == "+",
                digits.count <= Self.mostDigits,
                digits.allSatisfy({ $0.isASCII && $0.isNumber }), let count = Int(digits),
                count >= 1
            else { return nil }
            self = .by(sign == "-" ? -count : count)
        }

        /// As it is written after a colon; nil for the date's own period.
        var written: String? {
            switch self {
            case .next: Self.nextWord
            case .by(0): nil
            case .by(let count): count > 0 ? "+\(count)" : String(count)
            }
        }
    }

    /// What follows a period's `:`: a month's format, a move, or a format and then a move.
    static func periodFormat(_ text: String, for unit: CalendarPeriod.Unit) -> FieldFormat? {
        if let move = PeriodMove(text) { return .period(nil, move) }
        var format = text
        var move = PeriodMove.by(0)
        if let colon = text.lastIndex(of: ":") {
            guard let written = PeriodMove(text[text.index(after: colon)...]) else { return nil }
            move = written
            format = String(text[..<colon])
        }
        guard unit == .month, let template = DateTemplate(format), template.writesOnlyTheMonth
        else { return nil }
        // Two digits is how a month without a format is written.
        return .period(template == DateTemplate("MM") ? nil : template, move)
    }

    /// What follows a year's `:`: `yy`, whole years to move it by, or both in that order.
    static func yearFormat(_ text: String) -> FieldFormat? {
        let twoDigits = "yy"
        if text == twoDigits { return .twoDigitYear }
        let isShort = text.hasPrefix(twoDigits + ":")
        let move = isShort ? String(text.dropFirst(twoDigits.count + 1)) : text
        guard case .by(let years) = PeriodMove(move) else { return nil }
        return .movedYear(years, twoDigits: isShort)
    }
}
