/// A folder a document may belong in, below one the user pointed at.
public struct FilingPlace: Hashable, Sendable, Codable {
    /// What stands for the year in a folder's name.
    public static let yearMark = "{year}"

    /// The id of the folder pointed at.
    public let id: String
    /// The folders from there down, with `yearMark` in place of a year; empty for the folder
    /// pointed at itself.
    public let folders: [String]
    /// The year of the folder, nil for a folder of no year.
    public let year: Int?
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
        id: String, folders: [String], year: Int?, otherYear: Int? = nil, share: Double,
        documents: Int, documentsOfSender: Int
    ) {
        self.id = id
        self.folders = folders
        self.year = year
        self.otherYear = otherYear
        self.share = share
        self.documents = documents
        self.documentsOfSender = documentsOfSender
    }

    /// The folders with `year` in place of the mark.
    public func folders(in year: Int?) -> [String] {
        guard let year else { return folders }
        return folders.map { $0.replacing(Self.yearMark, with: String(year)) }
    }
}
