import Foundation

/// No text twice in a row between two fields (ADR 0165).
extension NameTemplate {
    /// The field that holds the rest of a name, which takes over an old name and so repeats
    /// what another field fills without the user choosing that.
    static let restOfNameField = "text"

    /// The last field written while only spaces and punctuation follow it: its name, its
    /// value, the length of the name up to its end, and where the run of fields it ends
    /// began in the name: fields with only spaces and punctuation between them.
    struct Seam {
        let field: String
        let value: String
        let end: Int
        let runStart: Int
    }

    /// Whether a repetition between these two fields, side by side, is left out: only next
    /// to the rest of the name. Two other fields that say the same were put there by the user.
    static func isRepeatSeam(_ first: String, _ second: String) -> Bool {
        first == restOfNameField || second == restOfNameField
    }

    /// What the field `next` is compared with: all the run of fields before it wrote when it
    /// is the rest of the name, which starts with the first of them, else the field beside it.
    static func compared(for next: String, at seam: Seam, in written: String) -> String {
        guard next == restOfNameField else { return seam.value }
        let characters = Array(written)
        return String(characters[seam.runStart..<min(seam.end, characters.count)])
    }

    /// `next` without the whole words at its start that repeat the end of `previous`, the
    /// longest such run, ignoring case, accents and what stands between the words, and
    /// without the spaces and punctuation that then lead it; `next` as it is when it repeats
    /// nothing. Empty when it repeats all.
    static func withoutRepeat(of previous: String, in next: String) -> String {
        let words = wordRanges(in: next)
        let said = wordRanges(in: previous).map { folded(previous[$0]) }
        let saying = words.map { folded(next[$0]) }
        for count in stride(from: min(said.count, saying.count), to: 0, by: -1)
        where Array(said.suffix(count)) == Array(saying.prefix(count)) {
            return String(next[words[count - 1].upperBound...])
                .trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        }
        return next
    }

    /// A word as it is compared: without case and accents.
    private static func folded(_ word: Substring) -> String {
        word.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }

    /// The ranges of the words in `text`: runs of letters and digits.
    private static func wordRanges(in text: String) -> [Range<String.Index>] {
        var ranges: [Range<String.Index>] = []
        var start: String.Index?
        for index in text.indices {
            let isWord = text[index].isLetter || text[index].isNumber
            if isWord, start == nil { start = index }
            if !isWord, let begun = start {
                ranges.append(begun..<index)
                start = nil
            }
        }
        if let begun = start { ranges.append(begun..<text.endIndex) }
        return ranges
    }
}
