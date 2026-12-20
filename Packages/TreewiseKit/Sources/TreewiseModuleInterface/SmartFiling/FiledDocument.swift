/// A document that is in a folder below one the user pointed at.
public struct FiledDocument: Hashable, Sendable, Codable {
    /// Treewise's number for it, by which it is taken out later.
    public let number: Int
    /// The document's name, without its extension.
    public let name: String
    /// The folders it is in, from the folder pointed at down; empty in that folder itself.
    public let folders: [String]
    /// What it says. Nil for a document the add-on was given before and that only has a new
    /// name or folder: what it says is known already.
    public let record: SmartFilingRecord?

    /// Describes a document in its folder.
    public init(number: Int, name: String, folders: [String], record: SmartFilingRecord?) {
        self.number = number
        self.name = name
        self.folders = folders
        self.record = record
    }
}
