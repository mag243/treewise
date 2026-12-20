/// How sure an add-on is of where a document belongs (ADR 0186).
public enum SmartFilingSureness: String, Hashable, Sendable, Codable, CaseIterable {
    /// It belongs in the first place.
    case ofOne
    /// It belongs in one of the first three.
    case ofOneOfThree
    /// Neither: for an answer the user asked for.
    case ofNone

    /// The places a proposal of one of several shows.
    public static let severalPlaces = 3
}
