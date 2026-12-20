import Foundation

/// A file below a folder the user pointed at, as filing keeps track of it (ADR 0189).
public struct SmartFilingFile: Hashable, Sendable, Codable {
    /// Which file it is, whatever its name and folder.
    public struct Key: Hashable, Sendable, Codable {
        /// The volume it is on.
        public let volume: String
        /// Its number there.
        public let file: UInt64

        /// Creates a key.
        public init(volume: String, file: UInt64) {
            self.volume = volume
            self.file = file
        }
    }

    /// Which file it is.
    public let key: Key
    /// The folders it is in, from the folder pointed at down.
    public let folders: [String]
    /// Its name with its extension.
    public let name: String
    /// Its size in bytes.
    public let size: Int64
    /// When its contents last changed.
    public let modified: Date

    /// Describes a file.
    public init(key: Key, folders: [String], name: String, size: Int64, modified: Date) {
        self.key = key
        self.folders = folders
        self.name = name
        self.size = size
        self.modified = modified
    }

    /// Whether this is `other` with the same contents, wherever it is.
    func hasContents(of other: SmartFilingFile) -> Bool {
        size == other.size && modified == other.modified
    }
}
