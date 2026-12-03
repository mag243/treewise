/// How a module read a file's contents, which what it found depends on: the pages it read
/// (ADR 0061) and the digest of the user's Recognition list it read with (ADR 0159).
public struct ContentReading: Hashable, Sendable, Codable {
    /// How many first pages of a PDF were read.
    public let pages: Int
    /// The Recognition list's digest, empty for no list.
    public let recognition: String
    /// The languages read in, by code (ADR 0162); empty for every one.
    public let languages: [String]

    /// Creates a way of reading.
    public init(pages: Int, recognition: String = "", languages: [String] = []) {
        self.pages = pages
        self.recognition = recognition
        self.languages = languages
    }
}

/// Keeps what modules found in files' contents, so a file is not read again (ADR 0059).
public protocol ContentValuesKeeping: Sendable {
    /// What `module` found in `item` reading it as `reading` says, if kept and still current.
    func values(of item: FileItem, module: String, reading: ContentReading) async
        -> [String: NameTemplate.Value]?
    /// Keeps what `module` found in `item` reading it as `reading` says.
    func keep(
        _ values: [String: NameTemplate.Value], of item: FileItem, module: String,
        reading: ContentReading
    ) async
}
