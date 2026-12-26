import Foundation

/// Pieces of names typed in Go to Folder, in any order, and how well a folder fits them
/// (ADR 0205).
public struct FolderQuery: Equatable, Sendable {
    /// How well a folder fits. A folder whose own name holds a piece is always greater than
    /// one that only has fitting folders above it.
    public struct Fit: Comparable, Sendable {
        /// Whether the folder's own name holds a piece.
        public let isOwn: Bool
        let points: Double

        public static func < (one: Fit, other: Fit) -> Bool {
            if one.isOwn != other.isOwn { return other.isOwn }
            return one.points < other.points
        }
    }

    /// What a piece is worth where it is found.
    private enum Points {
        static let wholeName = 130.0
        static let startOfWord = 100.0
        static let insideWord = 55.0
        /// The share a folder just above counts for; one further up counts for less.
        static let above = 0.35
        /// What each folder above costs, so the shorter way comes first.
        static let depth = 1.0
    }

    private static let folding: String.CompareOptions = [
        .caseInsensitive, .diacriticInsensitive, .widthInsensitive,
    ]

    /// The pieces, as typed.
    public let pieces: [String]
    /// Whether a path was typed, which is followed and not searched for: from the disk's top,
    /// from the home folder, or from the folder shown, as `../other` and `Sources/`.
    public let isPath: Bool

    public init(_ text: String) {
        pieces = text.split(whereSeparator: \.isWhitespace).map(String.init)
        isPath =
            text.contains("/") || pieces.first?.hasPrefix("~") == true
            || pieces == ["."] || pieces == [".."]
    }

    /// Whether nothing was typed yet.
    public var isEmpty: Bool { pieces.isEmpty }

    /// How well a folder fits, whose `names` are those of the folders above it, the outermost
    /// first, and its own last; nil when a piece is in none of them.
    public func fit(of names: [String]) -> Fit? {
        guard !isEmpty else { return nil }
        var points = 0.0
        var isOwn = false
        for piece in pieces {
            var best = 0.0
            for (distance, name) in names.reversed().enumerated() {
                let found = Self.points(for: piece, in: name)
                if distance == 0, found > 0 { isOwn = true }
                let share = distance == 0 ? 1 : Points.above / Double(distance)
                best = max(best, found * share)
            }
            guard best > 0 else { return nil }
            points += best
        }
        return Fit(isOwn: isOwn, points: points - Points.depth * Double(names.count))
    }

    /// Where the pieces are in `name`, from its start to its end, none over another; nowhere for
    /// a path.
    public func marks(in name: String) -> [Range<String.Index>] {
        guard !isPath else { return [] }
        let found = pieces.compactMap { name.range(of: $0, options: Self.folding) }
            .sorted { $0.lowerBound < $1.lowerBound }
        return found.reduce(into: []) { marks, next in
            guard let last = marks.last, next.lowerBound <= last.upperBound else {
                return marks.append(next)
            }
            marks[marks.count - 1] = last.lowerBound..<max(last.upperBound, next.upperBound)
        }
    }

    /// What `piece` is worth in `name`: its best place counts, as `in` in `Main invoices`.
    private static func points(for piece: String, in name: String) -> Double {
        var best = 0.0
        var rest = name.startIndex..<name.endIndex
        // A number fits anywhere in a longer one, as 26 in 2026.
        let isNumber = piece.allSatisfy(\.isNumber)
        while let found = name.range(of: piece, options: folding, range: rest) {
            if found == name.startIndex..<name.endIndex { return Points.wholeName }
            let startsWord =
                found.lowerBound == name.startIndex
                || !isPartOfWord(name[name.index(before: found.lowerBound)])
            if startsWord || isNumber { return Points.startOfWord }
            best = Points.insideWord
            rest = found.upperBound..<name.endIndex
        }
        return best
    }

    private static func isPartOfWord(_ character: Character) -> Bool {
        character.isLetter || character.isNumber
    }
}
