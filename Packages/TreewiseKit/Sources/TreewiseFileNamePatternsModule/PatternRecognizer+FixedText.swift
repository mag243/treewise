import Foundation
import TreewiseCore

/// What is fixed text in a series, and which series are parts of a choice (ADR 0064).
extension PatternRecognizer {
    /// The fixed text of one place in a series, of which `written` is what each name has
    /// there: what all names write the same, or what enough of them do
    /// (`PatternFit.isFixedText`) when every other name nearly writes it, by a typo or a
    /// cut-off end (`NearlySameText`).
    /// Nil when the names differ more, as the senders of a folder's invoices do: that place
    /// is `{text}`.
    ///
    /// A name that nearly writes it does not fit the pattern and is offered written right.
    static func fixedText(of written: [String]) -> String? {
        let counts = Dictionary(written.map { ($0, 1) }, uniquingKeysWith: +)
        // Among equals the first by name, so the same names always give the same pattern.
        let most = counts.max { ($0.value, $1.key) < ($1.value, $0.key) }
        guard let most else { return nil }
        if counts.count == 1 { return most.key }
        guard PatternFit.isFixedText(fits: most.value, of: written.count),
            counts.keys.allSatisfy({ NearlySameText.matches($0, most.key) })
        else { return nil }
        return most.key
    }

    /// The series of `large` that are parts of a choice, and how many pieces all of `large`
    /// share at their start: those whose own part, past what is shared, does not start with
    /// `{text}`. Such a part would fit the start of any name and be offered for every file;
    /// alone it is the `{text}` that holds the names in no series.
    ///
    /// The names of a series that is no part are held by that `{text}`, so the parts share
    /// only what those names start with too.
    ///
    /// With `textStarts`, a part that starts with `{text}` and says more stays one, for a
    /// reader that knows what that text is (`FileNamePatternsModule.derivedTemplates`).
    static func parts(of large: [(pieces: [Piece], count: Int)], textStarts: Bool)
        -> (parts: [(pieces: [Piece], count: Int)], shared: Int)
    {
        let shared = sharedStart(of: large.map(\.pieces))
        let parts = large.filter { serie in
            let own = serie.pieces.dropFirst(shared)
            return own.first != .field("{text}") || (textStarts && own.count > 1)
        }
        return (parts, shared)
    }

    /// The pieces with stretches of `{text}` that only spaces separate as one: a number
    /// that is no series is read with the words beside it (ADR 0067).
    static func withTextJoined(_ pieces: [Piece]) -> [Piece] {
        let text = Piece.field("{text}")
        var joined: [Piece] = []
        for piece in pieces {
            let count = joined.count
            if piece == text, count >= 2, joined[count - 2] == text,
                case .literal(let between) = joined[count - 1],
                between.allSatisfy({ $0 == " " })
            {
                joined.removeLast()
            } else {
                joined.append(piece)
            }
        }
        return joined
    }

    /// The pattern of a series with its optional ending, and how many names it holds, or
    /// nil when its names give none.
    static func pattern(
        of serie: (names: [Named], ending: String?), thisYear: Int?, ownDecides: Bool,
        numbersApart: Bool
    ) -> (pieces: [Piece], count: Int)? {
        let pieces = generalize(
            serie.names, thisYear: thisYear, ownDecides: ownDecides, numbersApart: numbersApart)
        guard let pieces else { return nil }
        // A number at the end read as text holds an ending already.
        var endsInNumber = false
        if case .number = serie.names[0].tokens.last { endsInNumber = true }
        let asText = endsInNumber && pieces.last == .field("{text}")
        let ending = asText ? nil : serie.ending
        return (pieces + (ending.map { [.literal("[" + $0 + "]")] } ?? []), serie.names.count)
    }
}
