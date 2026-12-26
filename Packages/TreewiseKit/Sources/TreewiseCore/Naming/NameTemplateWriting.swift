import Foundation

/// How a field's value is found and written.
extension NameTemplate {
    /// The key a field's value is found under: its name, or `folder:2` and higher for a
    /// folder further up (ADR 0089).
    static func key(of field: Field, format: FieldFormat?) -> String {
        switch format {
        case .level(let level): return folderKey(level: level)
        case .period(_, let move):
            return CalendarPeriod.Unit(rawValue: field.name).map { key(of: $0, move: move) }
                ?? field.valueKey
        default: return field.valueKey
        }
    }

    static func write(_ value: Value?, for field: Field, format: FieldFormat?) -> String? {
        switch (value, field.kind) {
        case (.date(let year, let month, let day), .date):
            return (format?.dateTemplate ?? .standard).write(year: year, month: month, day: day)
        case (.text(let code), .documentKind):
            return DocumentKind(rawValue: code).flatMap {
                FieldFormat.word(for: $0, format: format)
            }
        case (.text(let text), .period):
            return Int(text).flatMap { writePeriod($0, for: field, format: format) }
        case (.text(let text), .number), (.text(let text), .text), (.text(let text), .fixed),
            (.text(let text), .year), (.text(let text), .sequence):
            return write(text, format: format)
        default:
            return nil
        }
    }

    private static func write(_ text: String, format: FieldFormat?) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        switch format {
        case .twoDigitYear: return String(trimmed.suffix(2))
        case .movedYear(let years, let twoDigits):
            guard let year = Int(trimmed) else { return nil }
            return twoDigits ? TwoDigitYear.write(year + years) : String(year + years)
        case .textCase(let textCase): return textCase.apply(to: trimmed)
        default: return trimmed
        }
    }

    /// A period's number, or a month in its format.
    private static func writePeriod(_ number: Int, for field: Field, format: FieldFormat?)
        -> String?
    {
        guard let unit = CalendarPeriod.Unit(rawValue: field.name) else { return nil }
        guard case .period(let template?, _) = format, (1...12).contains(number) else {
            return padded(number, to: unit.width)
        }
        return template.write(year: 1, month: number, day: 1)
    }
}
