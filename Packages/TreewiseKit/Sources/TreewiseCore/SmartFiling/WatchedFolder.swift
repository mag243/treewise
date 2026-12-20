import Foundation

/// A folder of this Mac where Treewise proposes by itself where new files belong, as
/// Downloads (ADR 0185, ADR 0186).
public struct WatchedFolder: Hashable, Sendable, Codable, Identifiable {
    /// Its identity, whatever its path.
    public let id: UUID
    /// Where the folder is.
    public var path: String
    /// A bookmark that finds the folder after it was moved or renamed.
    public var bookmark: Data?
    /// Whether Treewise also proposes when it is sure of one of three folders and not of one.
    public var proposesOneOfThree = true
    /// Whether the files that were there when it was pointed at count too.
    public var includesFilesThere = false
    /// When it was pointed at.
    public let since: Date
    /// The files Treewise makes no proposal for, as the user dismissed it.
    public var dismissed: Set<SmartFilingFile.Key> = []

    /// Creates a watched folder.
    public init(id: UUID = UUID(), path: String, bookmark: Data? = nil, since: Date) {
        self.id = id
        self.path = path
        self.bookmark = bookmark
        self.since = since
    }

    /// Whether a file in the folder is one to propose for, by when it came there; one whose
    /// date is not known is taken for one that was there.
    public func watches(_ key: SmartFilingFile.Key, added: Date?) -> Bool {
        guard !dismissed.contains(key) else { return false }
        return includesFilesThere || added.map { $0 >= since } ?? false
    }
}
