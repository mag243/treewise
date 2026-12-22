import Foundation

/// What an add-on found in one document, which only the add-on can read (ADR 0189).
public struct SmartFilingRecord: Hashable, Sendable, Codable {
    /// The add-on's own writing.
    public let data: Data
    /// Whether the document says anything; a scan without text does not, and teaches by its
    /// name alone.
    public let saysSomething: Bool
    /// Whether the text in the document's pictures would tell more, as a sender's logo:
    /// reading it takes far longer than its text, so it is asked for only then (ADR 0163).
    public let wantsPictureText: Bool

    /// The record of a document that says nothing.
    public static let silent = SmartFilingRecord(data: Data(), saysSomething: false)

    /// Wraps what an add-on wrote.
    public init(data: Data, saysSomething: Bool = true, wantsPictureText: Bool = false) {
        self.data = data
        self.saysSomething = saysSomething
        self.wantsPictureText = wantsPictureText
    }
}
