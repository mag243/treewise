import Foundation

/// What an add-on learned from one folder the user pointed at, which only the add-on can
/// read (ADR 0189). Treewise keeps it and removes it with the folder (ADR 0187).
public struct SmartFilingMemory: Hashable, Sendable, Codable {
    /// The add-on's own writing.
    public let data: Data

    /// Wraps what an add-on wrote.
    public init(data: Data) {
        self.data = data
    }
}
