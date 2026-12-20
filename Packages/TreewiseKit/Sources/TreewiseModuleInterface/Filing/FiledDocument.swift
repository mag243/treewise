/// A document that is in a folder below one the user pointed at.
public struct FiledDocument: Hashable, Sendable, Codable {
    /// Treewise's number for it, by which it is taken out later.
    public let number: Int
    /// The document's name, without its extension.
    public let name: String
    /// The folders it is in, from the folder pointed at down; empty in that folder itself.
    public let folders: [String]
    /// What it says, nil for one that says nothing, as a scan without text.
    public let record: FilingRecord?

    /// Describes a document in its folder.
    public init(number: Int, name: String, folders: [String], record: FilingRecord?) {
        self.number = number
        self.name = name
        self.folders = folders
        self.record = record
    }
}
