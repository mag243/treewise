import Foundation

/// What an add-on found in a file's contents (ADR 0059, ADR 0169): the best value per field,
/// and per field every value it found, best first, with a score that says how likely it is
/// right. Treewise carries the candidates and shows no score; the add-on reads them back
/// where it proposes a name or recognizes a pattern.
public struct ContentFindings: Hashable, Sendable, Codable {
    /// The best value per field, as a field takes it.
    public var values: [String: NameTemplate.Value]
    /// Per field, the values found, the best first.
    public var candidates: [String: [ScoredValue]]

    /// Findings of `values`, with `candidates` where the add-on gives them.
    public init(
        values: [String: NameTemplate.Value] = [:], candidates: [String: [ScoredValue]] = [:]
    ) {
        self.values = values
        self.candidates = candidates
    }

    /// Whether nothing was found.
    public var isEmpty: Bool { values.isEmpty && candidates.isEmpty }

    /// The findings without a value that cannot be written; a value from an add-on comes
    /// from another process (ADR 0057).
    public var wellFormed: ContentFindings {
        ContentFindings(
            values: values.filter(\.value.isWellFormed),
            candidates: candidates.mapValues { $0.filter(\.value.isWellFormed) }
                .filter { !$0.value.isEmpty })
    }
}

/// A value an add-on found for a field, with how likely it is right.
///
/// Invariant: `score` lies between 0 and 1.
public struct ScoredValue: Hashable, Sendable, Codable {
    /// The value.
    public let value: NameTemplate.Value
    /// How likely it is right, from 0 to 1.
    public let score: Double

    /// A value with its score, kept between 0 and 1.
    public init(_ value: NameTemplate.Value, score: Double) {
        self.value = value
        self.score = min(1, max(0, score))
    }
}
