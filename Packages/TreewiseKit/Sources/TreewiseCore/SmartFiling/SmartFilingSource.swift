/// What the user chose for a folder Treewise learns from (ADR 0186): how many years of it are
/// read and what is left out. It is a part of the folder's settings, which go along to the
/// user's other Macs (ADR 0144); what was read does not.
public struct SmartFilingSource: Hashable, Sendable, Codable {
    /// The years read unless the user says otherwise.
    public static let usualYears = 5

    /// How many years are read, counted from the newest there; nil for all.
    public var years: Int?
    /// The folders left out with all that is in them, by their path below this one, each year
    /// in it as `SmartFilingYear.mark`.
    public var leftOut: Set<[String]> = []
    /// The folders whose documents were found to be copies, for the sheet and the report to say
    /// so, whether they are left out or ticked all the same.
    public var copies: Set<[String]> = []
    /// The folders of copies the user ticked all the same, so they are not left out again.
    public var keptIn: Set<[String]> = []
    /// The names of folders left out wherever they are, with `*` for any characters.
    public var leftOutNames: [String] = []
    /// The name of the device the folder was pointed at on, to show beside it.
    public var device: String?

    /// Creates the choice for a folder just pointed at.
    public init(years: Int? = usualYears, device: String? = nil) {
        self.years = years
        self.device = device
    }

    /// Ticks or unticks a folder.
    public mutating func setReads(_ folder: [String], _ reads: Bool) {
        if reads {
            leftOut.remove(folder)
            keptIn.insert(folder)
        } else {
            keptIn.remove(folder)
            leftOut.insert(folder)
        }
    }

    /// Leaves out the folders of copies found, but those the user ticked.
    public mutating func found(copies: [[String]]) {
        self.copies.formUnion(copies)
        leftOut.formUnion(Set(copies).subtracting(keptIn))
    }
}
