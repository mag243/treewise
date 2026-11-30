import Foundation
import TreewiseCore

extension FolderTemplateValues.Day {
    /// Today in the user's calendar, for a command's `{date}` and `{year}` and the examples
    /// of the keyword lists (ADR 0155, ADR 0156).
    public static var today: Self {
        let parts = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        return Self(year: parts.year ?? 0, month: parts.month ?? 1, day: parts.day ?? 1)
    }
}
