import Foundation
import TreewiseCore

/// What a module receives about one item the user chose (ADR 0057). It holds data
/// only: no path, and nothing that leads to the item or its folder. The folder's name
/// is a name, as the value of `{folder}` is (ADR 0067).
public struct NameRequest: Hashable, Sendable, Codable {
    /// An id for this request. It means nothing outside it.
    public let id: String
    /// The item's name.
    public let name: String
    /// The item's type, as a uniform type identifier.
    public let contentType: String
    /// The item's size in bytes, when known.
    public let byteCount: Int64?
    /// When the item was created, when known.
    public let created: Date?
    /// When the item was last changed, when known.
    public let modified: Date?
    /// The date the file itself suggests, with its source, when it has one.
    public let suggestedDate: SuggestedDate?
    /// The names of the other items in its folder, for recognizing a pattern.
    public let siblingNames: [String]
    /// The values the module found in the item's contents in the step before, by key, or
    /// none (ADR 0059): this request never holds the contents themselves.
    public var contentValues: [String: NameTemplate.Value] = [:]
    /// Per field, every value the module found in the item's contents, the best first, with
    /// its score (ADR 0169); empty where it gave none.
    public var contentCandidates: [String: [ScoredValue]] = [:]
    /// The name of the item's folder.
    public var folderName: String
    /// The folder's pattern for this module, which it may follow, or nil when it has none.
    public var pattern: String?
    /// The keys and the trial's dates, for a paid module (ADR 0071).
    public var licence: LicenceContext = .none

    /// Creates a request.
    public init(
        id: String, name: String, contentType: String, byteCount: Int64?, created: Date?,
        modified: Date?, suggestedDate: SuggestedDate? = nil, siblingNames: [String],
        contentValues: [String: NameTemplate.Value] = [:], folderName: String = "",
        pattern: String? = nil
    ) {
        self.id = id
        self.name = name
        self.contentType = contentType
        self.byteCount = byteCount
        self.created = created
        self.modified = modified
        self.suggestedDate = suggestedDate
        self.siblingNames = siblingNames
        self.contentValues = contentValues
        self.folderName = folderName
        self.pattern = pattern
    }
}
