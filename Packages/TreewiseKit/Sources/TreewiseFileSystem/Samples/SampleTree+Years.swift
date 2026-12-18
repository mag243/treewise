import Foundation

/// The archive's years (ADR 0178): two years' folders holding the same folders, so Rename
/// in All Years (ADR 0139) has a folder to rename in both. The samples alone hold them.
extension SampleTree {
    private static let day: TimeInterval = 24 * 3600

    /// The years' folders, the last of them the one the guide and the tour open.
    public static let years = ["2024", "2025"].map { Name(en: $0, nl: $0, de: $0) }
    /// The folder of a year that the guide and the tour rename in all years.
    public static let yearsTax = Name(en: "Tax", nl: "Belasting", de: "Steuer")

    private static let yearsFolders = [
        Name(en: "Bank", nl: "Bank", de: "Bank"),
        Name(en: "Insurance", nl: "Verzekering", de: "Versicherung"),
        yearsTax,
    ]
    /// How long ago the first year's folders were last changed, and how much later each
    /// year after it.
    private static let firstYearAge = 700.0
    private static let yearApart = 365.0

    static let yearEntries: [Entry] = years.enumerated().flatMap { index, year in
        let age = (firstYearAge - Double(index) * yearApart) * day
        return [Entry.samplesFolder(documents, archive, year, age: age)]
            + yearsFolders.map { .samplesFolder(documents, archive, year, $0, age: age) }
    }
}
