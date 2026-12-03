import Foundation
import TreewiseCore

/// What a module that reads contents receives about one file, in a step of its own (ADR
/// 0059): the file's facts and its content, but not its name or the names beside it, so a
/// module never sees contents and a folder's names in one request. Its answer depends on
/// the file only, so Treewise can keep it.
public struct ContentRequest: Hashable, Sendable, Codable {
    /// An id for this request. It means nothing outside it.
    public let id: String
    /// The file's type, as a uniform type identifier.
    public let contentType: String
    /// The file's size in bytes, when known.
    public let byteCount: Int64?
    /// When the file was created, when known.
    public let created: Date?
    /// When the file was last changed, when known.
    public let modified: Date?
    /// The content the module declared, as far as it could be extracted.
    public let content: ModuleContent
    /// The keys and the trial's dates, for a paid module (ADR 0071).
    public var licence: LicenceContext = .none
    /// The user's words and sender names, which come before the module's own (ADR 0159).
    public var recognition = RecognitionList()
    /// The languages to read the document in, by code, as `nl`, the user's (ADR 0162);
    /// empty for every language the add-on has words in.
    public var languages: [String] = []

    /// Creates a request.
    public init(
        id: String, contentType: String, byteCount: Int64?, created: Date?, modified: Date?,
        content: ModuleContent
    ) {
        self.id = id
        self.contentType = contentType
        self.byteCount = byteCount
        self.created = created
        self.modified = modified
        self.content = content
    }
}
