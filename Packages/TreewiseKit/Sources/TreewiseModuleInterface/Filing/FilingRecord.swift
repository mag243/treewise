import Foundation

/// What an add-on found in one document, which only the add-on can read (ADR 0189).
public struct FilingRecord: Hashable, Sendable, Codable {
    /// The add-on's own writing.
    public let data: Data

    /// Wraps what an add-on wrote.
    public init(data: Data) {
        self.data = data
    }
}
