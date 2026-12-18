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

    /// The series of `large` that are parts of a choice: those whose own part, past what
    /// all parts share at the start, does not start with `{text}`. Such a part would fit
    /// the start of any name and be offered for every file; alone it is the `{text}` that
    /// holds the names in no series.
    static func parts(of large: [(pieces: [Piece], count: Int)])
        -> [(pieces: [Piece], count: Int)]
    {
        var parts = large
        // Without a series the others can share more, so what was a part may be none.
        while true {
            let shared = sharedStart(of: parts.map(\.pieces))
            let kept = parts.filter { $0.pieces.dropFirst(shared).first != .field("{text}") }
            if kept.count == parts.count { return parts }
            parts = kept
        }
    }
}
