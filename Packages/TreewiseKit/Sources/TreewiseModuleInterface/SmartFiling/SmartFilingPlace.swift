import TreewiseCore

/// A folder a document may belong in, below one the user pointed at.
public struct SmartFilingPlace: Hashable, Sendable, Codable {
    /// What stands for the year in a folder's name.
    public static let yearMark = SmartFilingYear.mark

    /// The id of the folder pointed at.
    public let id: String
    /// The folders from there down, with `yearMark` in place of a year and a template's mark
    /// in place of a month, a quarter or a half (ADR 0190); empty for the folder pointed at
    /// itself.
    public let folders: [String]
    /// The year of the folder, nil for a folder of no year.
    public let year: Int?
    /// The month of the folder, 1 to 12, for one of a month, a quarter or a half; nil for
    /// one of none.
    public let month: Int?
    /// The other year the document gives, where it is of one year and about another.
    public let otherYear: Int?
    /// How well it fits beside the other places, from 0 to 1.
    public let share: Double
    /// How many documents are there, in every year.
    public let documents: Int
    /// How many of those are from the document's sender.
    public let documentsOfSender: Int

    /// Creates a place.
    public init(
        id: String, folders: [String], year: Int?, month: Int? = nil, otherYear: Int? = nil,
        share: Double,
        documents: Int, documentsOfSender: Int
    ) {
        self.id = id
        self.folders = folders
        self.year = year
        self.month = month
        self.otherYear = otherYear
        self.share = share
        self.documents = documents
        self.documentsOfSender = documentsOfSender
    }

    /// The folders with `year` and the place's month in place of the marks.
    public func folders(in year: Int?) -> [String] {
        SmartFilingPeriods.folders(folders, in: year, month: month)
    }
}
